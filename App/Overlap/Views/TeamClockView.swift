import SwiftUI
import UIKit

/// The one screen: each time zone's time next to yours, for the team picked at the top.
/// Slide the ruler at the bottom with your thumb and every time moves together. The blue band on the ruler
/// is when you and everyone on the team are all in working hours.
struct TeamClockView: View {
    @Environment(AppModel.self) private var model
    @AppStorage(SettingsKey.use24) private var use24 = false
    @AppStorage(SettingsKey.zulu) private var zulu = false
    @AppStorage(SettingsKey.myStart) private var myStart = 9 * 60
    @AppStorage(SettingsKey.myEnd) private var myEnd = 17 * 60
    @AppStorage(SettingsKey.team) private var selectedTeamID = ""
    @AppStorage(SettingsKey.myName) private var myName = ""

    @State private var now = Date()
    @State private var isNow = true
    /// Midnight today. The ruler starts here and runs a year ahead.
    @State private var baseDay = Calendar.current.startOfDay(for: .now)
    @State private var pickingDate = false
    @State private var minutes: Double = TeamClockView.nowMinutes()
    @State private var scrollToken = 0
    @State private var editingTeam: Team?
    @State private var startFromMeeting = false
    @State private var reorderingTeams = false
    @State private var addingNew = false
    @State private var settingZones: [UUID]?
    /// Rows tapped open to show each person's city.
    @State private var expandedRows: Set<String> = []
    @State private var showSettings = false
    @State private var placing: Person?
    @State private var copied = false

    private var clock: Clock { Clock(use24: use24) }

    static func nowMinutes() -> Double {
        Double(TimeMath.minutesOfDay(.now, in: .current))
    }

    private var currentTeam: Team? {
        model.teams.first { $0.id.uuidString == selectedTeamID } ?? model.teams.first
    }

    private var shownDate: Date {
        isNow ? now : (Calendar.current.date(byAdding: .minute, value: Int(minutes), to: baseDay) ?? baseDay)
    }

    private func day(_ index: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: index, to: baseDay) ?? baseDay
    }

    var body: some View {
        let date = shownDate
        let members = currentTeam.map { model.members(of: $0) } ?? []
        let groups = TeamClock.groups(members, at: date)
        let mates = TeamClock.sameTime(members, at: date)
        let unplaced = members.filter { !$0.isPlaced }
        let shownDay = Calendar.current.startOfDay(for: date)
        let todayShared = TeamClock.sharedRanges(on: shownDay, people: members, myStart: myStart, myEnd: myEnd)
        let minuteOfShownDay = Calendar.current.dateComponents([.minute], from: shownDay, to: date).minute ?? 0
        let inShared = todayShared.contains { $0.contains(minuteOfShownDay) }

        VStack(spacing: 0) {
            topBar(date: date)
            teamPills
            if !unplaced.isEmpty { needsZone(unplaced) }
            if members.isEmpty {
                emptyState
                Spacer(minLength: 0)
            } else {
                ScrollView {
                    rowsCard(groups, date: date)
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxHeight: .infinity)
            }
            YourCardLine(date: date, now: now, isNow: isNow, mates: mates, clock: clock,
                         myStart: myStart, myEnd: myEnd, inShared: inShared)
                .contextMenu {
                    ForEach(mates) { p in
                        Button("Edit \(p.shownName)", systemImage: "pencil") { placing = p }
                    }
                }
                .accessibilityActions {
                    ForEach(mates) { p in
                        Button("Edit \(p.shownName)") { placing = p }
                    }
                }
                .onTapGesture(count: 2) { returnToNow() }
                .padding(.horizontal, 16)
                .padding(.top, 6)
            sharedLine(members: members, ranges: todayShared, inShared: inShared, day: shownDay)
            ThumbRuler(minutes: $minutes, scrollToken: scrollToken, use24: use24,
                       valueText: "\(clock.shortDay(date)), \(clock.time(date))",
                       nowMinute: isNow ? nil : Int(Self.nowMinutes()),
                       dayTag: { d in d == 0 ? "TODAY" : clock.dayTag(day(d)) },
                       shared: { d in
                           TeamClock.sharedRanges(on: day(d), people: members, myStart: myStart, myEnd: myEnd)
                       }) {
                isNow = false
                copied = false
            }
            controls(groups: groups, date: date)
        }
        .background(Theme.ground)
        // One soft tap when the needle enters or leaves the time everyone's in hours.
        .sensoryFeedback(.impact(weight: .light, intensity: 0.7), trigger: inShared)
        .task {
            // Keep "Now" current while the screen is open.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(20))
                let fresh = Date()
                if TimeMath.minutesOfDay(fresh, in: .current) != TimeMath.minutesOfDay(now, in: .current) {
                    let newDay = Calendar.current.startOfDay(for: fresh)
                    if newDay != baseDay {
                        if !isNow { minutes = max(0, minutes - 1440) }
                        baseDay = newDay
                    }
                    now = fresh
                    if isNow {
                        minutes = Self.nowMinutes()
                        scrollToken += 1
                    }
                }
            }
        }
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(2))
            copied = false
        }
        .sheet(item: $editingTeam) { t in
            TeamEditor(team: t, startFromMeeting: startFromMeeting) { saved in selectedTeamID = saved.id.uuidString }
                .onDisappear { startFromMeeting = false }
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .sheet(isPresented: $reorderingTeams) { TeamOrderSheet() }
        .sheet(isPresented: $addingNew) {
            PersonEditor(person: Person(name: "", city: "", timeZoneID: "")) { saved in
                guard var t = currentTeam else { return }
                if !t.memberIDs.contains(saved.id) { t.memberIDs.append(saved.id) }
                model.saveTeam(t)
            }
        }
        .sheet(isPresented: Binding(get: { settingZones != nil }, set: { if !$0 { settingZones = nil } })) {
            ZoneSetupSheet(ids: settingZones ?? [])
        }
        .sheet(isPresented: $pickingDate) {
            DayPickerSheet(day: Calendar.current.startOfDay(for: shownDate),
                           range: baseDay...(Calendar.current.date(byAdding: .day, value: ThumbRuler.days - 1, to: baseDay) ?? baseDay)) { picked in
                if let picked { jump(to: picked) } else { returnToNow() }
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(item: $placing) { p in PersonEditor(person: p) }
    }

    private func returnToNow() {
        now = Date()
        isNow = true
        baseDay = Calendar.current.startOfDay(for: now)
        minutes = Self.nowMinutes()
        scrollToken += 1
    }

    /// A day picked from the calendar: same time of day, on that day.
    private func jump(to day: Date) {
        let start = Calendar.current.startOfDay(for: day)
        if Calendar.current.isDate(start, inSameDayAs: now) && isNow { return }
        let timeOfDay = isNow ? Self.nowMinutes() : minutes.truncatingRemainder(dividingBy: 1440)
        baseDay = Calendar.current.startOfDay(for: now)
        let ahead = Calendar.current.dateComponents([.day], from: baseDay, to: start).day ?? 0
        let clamped = max(0, min(ThumbRuler.days - 1, ahead))
        minutes = Double(clamped * 1440) + (timeOfDay / 15).rounded() * 15
        isNow = false
        copied = false
        scrollToken += 1
    }

    // MARK: Parts

    /// One line: the date on the left, edit team and settings on the right. The highlighted team button names the team.
    private func topBar(date: Date) -> some View {
        HStack(spacing: 8) {
            Button {
                pickingDate = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "calendar")
                    Text(clock.shortDay(date))
                    Image(systemName: "chevron.down").font(.caption2.weight(.bold))
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.accentDeep)
                .padding(.horizontal, 12)
                .frame(minHeight: 34)
                .background(Theme.card, in: Capsule())
                .padding(.vertical, 5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Day: \(clock.dayTitle(date))")
            .accessibilityHint("Pick another day")
            Spacer(minLength: 8)
            CircleButton(symbol: "person.2", label: "Edit team") { editingTeam = currentTeam }
            CircleButton(symbol: "gearshape", label: "Settings") { showSettings = true }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    private var teamPills: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(model.teams) { t in
                        let on = t.id == currentTeam?.id
                        Button {
                            selectedTeamID = t.id.uuidString
                        } label: {
                            Text(on ? "\(t.name) · \(t.memberIDs.count)" : t.name)
                                .font(.subheadline.weight(on ? .bold : .semibold))
                                .foregroundStyle(on ? Theme.onAccent : Theme.ink)
                                .padding(.horizontal, 14)
                                .frame(minHeight: 36)
                                .background(on ? Theme.accent : Theme.card, in: Capsule())
                                .padding(.vertical, 4)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .id(t.id)
                        .accessibilityLabel("\(t.name), \(t.memberIDs.count) people")
                        .accessibilityAddTraits(on ? .isSelected : [])
                        .contextMenu {
                            Button("Edit team", systemImage: "pencil") { editingTeam = t }
                            if model.teams.count > 1 {
                                Button("Reorder teams", systemImage: "arrow.left.arrow.right") { reorderingTeams = true }
                            }
                        }
                        .accessibilityAction(named: "Edit team") { editingTeam = t }
                    }
                    Button {
                        editingTeam = Team(name: "")
                    } label: {
                        Image(systemName: "plus")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Theme.accent)
                            .frame(width: 36, height: 36)
                            .background(Theme.card, in: Circle())
                            .padding(4)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("New team")
                }
                .padding(.horizontal, 16)
            }
            .mask(
                HStack(spacing: 0) {
                    Rectangle()
                    LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 24)
                }
            )
            .onAppear { if let id = currentTeam?.id { proxy.scrollTo(id, anchor: .center) } }
        }
        .padding(.vertical, 2)
    }

    private func needsZone(_ list: [Person]) -> some View {
        Button {
            settingZones = list.map(\.id)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "mappin.and.ellipse")
                    .foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)
                Text(list.count == 1 ? "\(list[0].shownName) needs a time zone" : "\(list.count) people need a time zone")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Text("Set time zones")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.accentDeep)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }

    /// First launch, or an empty team: explain the app and offer the fastest start.
    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "clock")
                .font(.system(size: 40, weight: .regular))
                .foregroundStyle(Theme.accent)
                .accessibilityHidden(true)
            Text("See your team's time next to yours")
                .font(.title3.weight(.bold))
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
            Text("Start from a meeting you already have, like a daily sync. Everyone invited comes in, and you set their time zones in a few taps.")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
            Button {
                startFromMeeting = true
                editingTeam = currentTeam ?? Team(name: "")
            } label: {
                Text("Start from a meeting")
                    .font(.body.weight(.bold))
                    .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.borderedProminent)
            .padding(.top, 4)
            Button("Add someone new") { addingNew = true }
                .font(.body.weight(.semibold))
                .frame(minHeight: 44)
        }
        .padding(20)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    private func rowsCard(_ groups: [ZoneGroup], date: Date) -> some View {
        VStack(spacing: 0) {
            if groups.isEmpty {
                Text("Everyone on this team is at your time.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, minHeight: 60)
            }
            ForEach(Array(groups.enumerated()), id: \.element.id) { i, g in
                if i > 0 { Rectangle().fill(Theme.hair).frame(height: 1) }
                let open = expandedRows.contains(g.id)
                ZoneRowView(group: g, date: date, clock: clock, expanded: open)
                    .contentShape(Rectangle())
                    .onTapGesture { toggle(g.id) }
                    .accessibilityAddTraits(.isButton)
                    .accessibilityValue(open ? "Cities shown" : "")
                    .accessibilityHint(open ? "Hides cities" : "Shows each person's city")
                    .contextMenu {
                        ForEach(g.people) { p in
                            Button("Edit \(p.shownName)", systemImage: "pencil") { placing = p }
                        }
                    }
                    .accessibilityActions {
                        ForEach(g.people) { p in
                            Button("Edit \(p.shownName)") { placing = p }
                        }
                    }
            }
        }
        .padding(.horizontal, 14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .padding(.horizontal, 16)
        .padding(.vertical, 2)
    }

    private func toggle(_ id: String) {
        if expandedRows.contains(id) { expandedRows.remove(id) } else { expandedRows.insert(id) }
    }

    /// One steady line above the ruler: "Everyone's in hours 12 pm to 5 pm", "Everyone's in hours until 5 pm"
    /// while you're inside that time, or "No shared hours on Thu".
    private func sharedLine(members: [Person], ranges: [Range<Int>], inShared: Bool, day: Date) -> some View {
        let placed = members.contains(where: \.isPlaced)
        // Always one line of the same height, so nothing below it moves.
        let text: String = {
            guard placed else { return " " }
            guard let r = ranges.first,
                  let a = Calendar.current.date(byAdding: .minute, value: r.lowerBound, to: day),
                  let b = Calendar.current.date(byAdding: .minute, value: r.upperBound, to: day) else {
                return "No shared hours on \(clock.weekday(day))"
            }
            return inShared ? "Everyone's in hours until \(clock.time(b))" : "Everyone's in hours \(clock.time(a)) to \(clock.time(b))"
        }()
        return Text(text)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(inShared ? Theme.accentDeep : Theme.muted)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 12)
            .contentTransition(.opacity)
    }

    private func controls(groups: [ZoneGroup], date: Date) -> some View {
        HStack {
            if !isNow {
                Button {
                    returnToNow()
                } label: {
                    Text("Back to now")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.onAccent)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 36)
                        .background(Theme.accent, in: Capsule())
                        .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
            }
            Spacer()
            Button {
                UIPasteboard.general.string = TeamClock.copyText(at: date, groups: groups, clock: clock, zulu: zulu,
                                                                 dayLabel: Calendar.current.isDateInToday(date) ? nil : clock.shortDay(date),
                                                                 myName: myName)
                copied = true
            } label: {
                Label(copied ? "Copied" : "Copy times", systemImage: copied ? "checkmark" : "doc.on.doc")
                    .font(.body.weight(.semibold))
                    .frame(minHeight: 44)
            }
            .sensoryFeedback(.success, trigger: copied) { _, new in new }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
    }
}

// MARK: - Colors for the time of day

/// Colors that go with each symbol. Shades are light (dark in dark mode) so the time stays readable;
/// times are never faded.
enum MarkStyle {
    static func symbolColor(_ m: ClockMark) -> Color {
        switch m.symbol {
        case "sunrise.fill": return Color(light: 0xC26A1E, dark: 0xF0A860)
        case "sunset.fill": return Color(light: 0x6C58A8, dark: 0xB3A2EA)
        case "moon.fill": return Color(light: 0x34416B, dark: 0xA9B6E6)
        default: return Color(light: 0xB7791F, dark: 0xE9B24F)
        }
    }

    static func tint(_ m: ClockMark) -> Color {
        switch m.symbol {
        case "sunrise.fill": return Color(light: 0xFBEBD9, dark: 0x3A2A18)
        case "sunset.fill": return Color(light: 0xECE7F6, dark: 0x2C2644)
        case "moon.fill": return Color(light: 0xE6E9F2, dark: 0x1E2540)
        default: return .clear
        }
    }

    static let label = Theme.muted
    static let pill = Theme.chip
}

// MARK: - Pieces

/// The symbol and the time, with am/pm smaller. Shaded off hours; always full strength.
struct TimePill: View {
    let mark: ClockMark
    let time: String
    let timeSize: CGFloat

    var body: some View {
        let parts = TimePill.split(time)
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: mark.symbol)
                .font(.system(size: timeSize * 0.62, weight: .semibold))
                .foregroundStyle(MarkStyle.symbolColor(mark))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: timeSize * 0.9)
                .alignmentGuide(.firstTextBaseline) { d in d[.bottom] - timeSize * 0.08 }
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(parts.main)
                    .font(.system(size: timeSize, weight: .semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                if let ap = parts.suffix {
                    Text(ap)
                        .font(.system(size: timeSize * 0.55, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                }
            }
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
            .fixedSize()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(MarkStyle.tint(mark), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .animation(.easeInOut(duration: 0.15), value: mark)
    }

    /// "3:45 pm" -> ("3:45", "pm"); "15:45" -> ("15:45", nil).
    static func split(_ time: String) -> (main: String, suffix: String?) {
        let parts = time.split(separator: " ")
        if parts.count == 2 { return (String(parts[0]), String(parts[1])) }
        return (time, nil)
    }
}

/// Gray circle with initials, for anyone without a picture. Gray so color keeps its meaning.
struct Initials: View {
    let text: String
    let size: CGFloat

    var body: some View {
        Text(text)
            .font(.system(size: size * 0.4, weight: .bold))
            .foregroundStyle(Theme.avatarInk)
            .frame(width: size, height: size)
            .background(Theme.avatar)
    }
}

/// The person's picture if Graham added one, otherwise their initials.
struct Avatar: View {
    @Environment(AppModel.self) private var model
    let person: Person
    let size: CGFloat

    var body: some View {
        let _ = model.photoVersion
        Group {
            if let img = PhotoStore.image(for: person.id) {
                Image(uiImage: img).resizable().scaledToFill()
            } else {
                Initials(text: person.initials, size: size)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().stroke(Theme.line, lineWidth: 1))
        .accessibilityHidden(true)
    }
}

/// A person with their city, shown when a row is tapped open.
struct NameLine: View {
    let person: Person
    @ScaledMetric(relativeTo: .headline) private var avatarSize: CGFloat = 28

    var body: some View {
        HStack(alignment: .center, spacing: 9) {
            Avatar(person: person, size: avatarSize)
            Text(person.shownName)
                .font(.headline)
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .layoutPriority(1)
            Text(person.city)
                .font(.footnote)
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
        }
        .frame(minHeight: 34, alignment: .leading)
    }
}

/// One time zone: zone and time on the first line, names side by side under it. Tap to show cities.
struct ZoneRowView: View {
    let group: ZoneGroup
    let date: Date
    let clock: Clock
    let expanded: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .title) private var timeSize: CGFloat = 30
    @ScaledMetric(relativeTo: .headline) private var avatarSize: CGFloat = 26

    var body: some View {
        let mark = TeamClock.mark(for: group, at: date)
        let shift = TimeMath.dayShift(date, tz: group.timeZone, base: .current)
        let day = shift == 0 ? nil : clock.weekday(date, in: group.timeZone)
        let time = clock.time(date, in: group.timeZone)
        let note = [mark.status.word, day].compactMap { $0 }.joined(separator: " · ")
        let zone = TeamClock.zoneName(group.timeZone, at: date)
        let offset = TimeMath.offsetLabel(group.offsetMinutes)
        let pill = TimePill(mark: mark, time: time, timeSize: min(timeSize, 44))
        let zoneLine = HStack(spacing: 7) {
            Text(zone)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
            Text(offset)
                .font(.footnote.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.muted)
                .padding(.horizontal, 8)
                .padding(.vertical, 1)
                .background(Theme.chip, in: Capsule())
                .fixedSize()
        }

        VStack(alignment: .leading, spacing: 6) {
            if dynamicTypeSize.isAccessibilitySize {
                zoneLine
                pill
            } else {
                HStack(alignment: .center, spacing: 8) {
                    zoneLine.frame(maxWidth: .infinity, alignment: .leading)
                    pill.layoutPriority(1)
                }
            }
            if expanded {
                ForEach(group.people) { p in NameLine(person: p) }
                if !note.isEmpty {
                    Text(note)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            } else {
                HStack(alignment: .center, spacing: 8) {
                    HStack(spacing: -7) {
                        ForEach(group.people.prefix(4)) { p in
                            Avatar(person: p, size: avatarSize)
                                .overlay(Circle().stroke(Theme.card, lineWidth: 2))
                        }
                    }
                    Text(group.people.map(\.shownName).joined(separator: " · "))
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if !note.isEmpty {
                        Text(note)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(Theme.muted)
                            .fixedSize()
                    }
                }
            }
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(mark: mark, time: time, day: day))
    }

    private func spoken(mark: ClockMark, time: String, day: String?) -> String {
        let zone = TeamClock.zoneName(group.timeZone, at: date)
        let people = group.people.map { "\($0.shownName), \($0.city)" }.joined(separator: ". ")
        let dayPart = day.map { " \($0)" } ?? ""
        return "\(zone), \(TimeMath.offsetWords(group.offsetMinutes)). \(time)\(dayPart), \(mark.status.spoken). \(people)."
    }
}

/// Your time, joined to the ruler. "You" and what the needle shows on the left, the time on the right.
struct YourCardLine: View {
    let date: Date
    let now: Date
    let isNow: Bool
    let mates: [Person]
    let clock: Clock
    let myStart: Int
    let myEnd: Int
    let inShared: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .largeTitle) private var timeSize: CGFloat = 34
    @ScaledMetric(relativeTo: .title2) private var youSize: CGFloat = 20
    @ScaledMetric(relativeTo: .title2) private var badgeSize: CGFloat = 26

    /// The time grows with larger text up to a size that still fits a small iPhone.
    static func cappedTime(_ scaled: CGFloat) -> CGFloat { min(scaled, 44) }

    /// 10:45 pm today: two-digit hour, the widest a time gets.
    static var widestTime: Date {
        Calendar.current.date(bySettingHour: 22, minute: 45, second: 0, of: Date()) ?? Date()
    }

    var body: some View {
        let mark = TeamClock.mark(minutes: TimeMath.minutesOfDay(date, in: .current), workStart: myStart, workEnd: myEnd)
        let time = clock.time(date)
        let caption = YourCardLine.caption(date: date, now: now, isNow: isNow, inShared: inShared, clock: clock)
        let left = VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                Image(systemName: "person.fill")
                    .font(.system(size: badgeSize * 0.45, weight: .semibold))
                    .foregroundStyle(Theme.onAccent)
                    .frame(width: badgeSize, height: badgeSize)
                    .background(Theme.accent, in: Circle())
                    .accessibilityHidden(true)
                Text("You")
                    .font(.system(size: youSize, weight: .bold))
                    .foregroundStyle(Theme.ink)
            }
            Text(caption)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.accentDeep)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .contentTransition(.opacity)
            if !mates.isEmpty {
                (Text("Also: ").foregroundColor(Theme.muted)
                 + Text(mates.map(\.shownName).joined(separator: ", ")).bold().foregroundColor(Theme.ink))
                    .font(.footnote)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        let size = YourCardLine.cappedTime(timeSize)
        let right = VStack(alignment: .trailing, spacing: 3) {
            // The widest time is laid out hidden underneath, so the time never changes the card's width.
            ZStack(alignment: .trailing) {
                TimePill(mark: mark, time: clock.time(YourCardLine.widestTime), timeSize: size).hidden()
                TimePill(mark: mark, time: time, timeSize: size)
            }
            // The word's line is always kept, so the card's height never changes.
            Text(mark.status.word ?? " ")
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.muted)
                .padding(.trailing, 8)
                .accessibilityHidden(mark.status.word == nil)
        }

        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) { left; right }
            } else {
                HStack(alignment: .center, spacing: 10) {
                    left.frame(maxWidth: .infinity, alignment: .leading)
                    right.fixedSize()
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(mark: mark, time: time, caption: caption))
        .accessibilityHint("Double-tap twice quickly to go back to now")
    }

    static func caption(date: Date, now: Date, isNow: Bool, inShared: Bool, clock: Clock) -> String {
        let when = isNow ? "Now" : TeamClock.whenLabel(date, now: now, clock: clock)
        return "\(when) · \(TeamClock.zoneName(.current, at: date))"
    }

    private func spoken(mark: ClockMark, time: String, caption: String) -> String {
        let others = mates.map(\.shownName).joined(separator: ", ")
        let with = others.isEmpty ? "" : " Also at your time: \(others)."
        let shared = inShared ? " Everyone's in hours." : ""
        return "You. \(caption).\(shared) \(time) \(TeamClock.zoneName(.current, at: date)), \(mark.status.spoken).\(with)"
    }
}

// MARK: - Ruler

/// Edge-to-edge ruler for your thumb. The blue needle marks your time; it moves in 15-minute steps.
/// It starts at midnight today and keeps going a year ahead. A band under the ticks shows when everyone is in hours.
struct ThumbRuler: View {
    /// Minutes from midnight today.
    @Binding var minutes: Double
    let scrollToken: Int
    let use24: Bool
    let valueText: String
    /// The current time as minutes from midnight today, shown as a small dot when you've moved away from it.
    let nowMinute: Int?
    /// The tag for a day, counted from today: "THU 10".
    let dayTag: (Int) -> String
    /// When everyone is in hours on a day, counted from today, as minutes from that midnight.
    let shared: (Int) -> [Range<Int>]
    let onUserMove: () -> Void

    @State private var position = ScrollPosition(edge: .leading)
    @State private var userScrolling = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let perHour: CGFloat = 64
    static let height: CGFloat = 86
    static let days = 366
    private var perMinute: CGFloat { Self.perHour / 60 }
    private var lastMinute: Double { Double(Self.days * 1440 - 15) }

    var body: some View {
        GeometryReader { geo in
            let half = geo.size.width / 2
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 0) {
                    Color.clear.frame(width: half, height: Self.height)
                    ForEach(0..<Self.days, id: \.self) { d in
                        RulerDay(tag: dayTag(d), use24: use24, isLast: d == Self.days - 1,
                                 shared: shared(d), nowMinute: d == 0 ? nowMinute : nil)
                            .frame(width: Self.perHour * 24, height: Self.height)
                    }
                    Color.clear.frame(width: half, height: Self.height)
                }
            }
            .scrollPosition($position)
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x } action: { _, x in
                guard userScrolling else { return }
                let raw = Double(x / perMinute)
                let snapped = min(lastMinute, max(0, (raw / 15).rounded() * 15))
                if snapped != minutes {
                    minutes = snapped
                    onUserMove()
                }
            }
            .onScrollPhaseChange { _, phase in
                userScrolling = phase == .interacting || phase == .decelerating
                if phase == .idle { scroll(animated: true) }
            }
            .onAppear { scroll(animated: false) }
            .onChange(of: scrollToken) { scroll(animated: true) }
            .overlay(alignment: .top) {
                // The needle, with a round cap so it reads as a handle.
                VStack(spacing: 0) {
                    Circle().fill(Theme.accent).frame(width: 12, height: 12)
                    Capsule().fill(Theme.accent).frame(width: 4, height: 46).padding(.top, -4)
                }
                .padding(.top, -6)
                .allowsHitTesting(false)
            }
            .overlay(alignment: .bottomLeading) {
                let day = Int(minutes) / 1440
                if day > 0 {
                    DayTagView(text: dayTag(day))
                        .padding(.leading, 12)
                        .padding(.bottom, 28)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Time to try")
            .accessibilityValue(valueText)
            .accessibilityHint("Swipe up or down to move by 15 minutes")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: step(15)
                case .decrement: step(-15)
                @unknown default: break
                }
            }
            .accessibilityAction(named: "Later") { step(15) }
            .accessibilityAction(named: "Earlier") { step(-15) }
        }
        .frame(height: Self.height)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .sensoryFeedback(.selection, trigger: Int(minutes) / 15)
        .sensoryFeedback(.impact(weight: .medium, intensity: 0.5), trigger: Int(minutes) / 60)
    }

    private func step(_ by: Double) {
        let base = by > 0 ? (minutes / 15).rounded(.down) * 15 : (minutes / 15).rounded(.up) * 15
        minutes = min(lastMinute, max(0, base + by))
        onUserMove()
        scroll(animated: false)
    }

    static func hourLabel(_ h: Int, use24: Bool) -> String {
        let hh = h % 24
        if use24 { return String(format: "%02d", hh) }
        let h12 = (hh + 11) % 12 + 1
        return "\(h12)\(hh < 12 ? "a" : "p")"
    }

    private func scroll(animated: Bool) {
        let x = CGFloat(minutes) * perMinute
        if animated && !reduceMotion {
            withAnimation(.snappy) { position.scrollTo(x: x) }
        } else {
            position.scrollTo(x: x)
        }
    }
}

/// A dark tag naming a day on the ruler.
struct DayTagView: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(Theme.ground)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 8)
            .frame(height: 18)
            .background(Theme.ink, in: Capsule())
    }
}

/// One day of the ruler: ticks, a label every hour, a tag at midnight, and the band when everyone is in hours.
struct RulerDay: View {
    let tag: String
    let use24: Bool
    let isLast: Bool
    let shared: [Range<Int>]
    let nowMinute: Int?

    var body: some View {
        Canvas { ctx, size in
            let perQuarter = size.width / 96
            let perMinute = size.width / 1440
            // The band: everyone in hours.
            for r in shared {
                let rect = CGRect(x: CGFloat(r.lowerBound) * perMinute, y: 60,
                                  width: CGFloat(r.count) * perMinute, height: 9)
                let path = Path(roundedRect: rect, cornerRadius: 4.5)
                ctx.fill(path, with: .color(Theme.sharedFill))
                ctx.stroke(path, with: .color(Theme.sharedEdge), lineWidth: 1)
                if rect.width >= 130 {
                    let label = Text("Everyone in hours").font(.caption2.weight(.semibold)).foregroundStyle(Theme.sharedInk)
                    ctx.draw(label, at: CGPoint(x: rect.minX + 6, y: rect.maxY + 8), anchor: .leading)
                }
            }
            let end = isLast ? 96 : 95
            for q in 0...end {
                let x = max(1, min(size.width - 1, CGFloat(q) * perQuarter))
                let isHour = q % 4 == 0
                let isHalf = q % 2 == 0
                let isMidnight = q % 96 == 0
                let h: CGFloat = isMidnight ? 40 : (isHour ? 28 : (isHalf ? 18 : 10))
                var path = Path()
                path.move(to: CGPoint(x: x, y: isMidnight ? 0 : 6))
                path.addLine(to: CGPoint(x: x, y: isMidnight ? 40 : 6 + h))
                let color = isMidnight || isHour ? Theme.tickHour : (isHalf ? Theme.tickHalf : Theme.tickQuarter)
                ctx.stroke(path, with: .color(color), lineWidth: isMidnight ? 2.5 : (isHour ? 1.5 : 1))
                // No label at 1 am: the day's tag sits there.
                if isHour && q > 4 && q < 96 {
                    let label = Text(ThumbRuler.hourLabel(q / 4, use24: use24))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.muted)
                    ctx.draw(label, at: CGPoint(x: x, y: 6 + h + 11))
                }
            }
            if let n = nowMinute {
                let dot = CGRect(x: CGFloat(n) * perMinute - 3.5, y: 0, width: 7, height: 7)
                ctx.fill(Path(ellipseIn: dot), with: .color(Theme.accent))
            }
        }
        .overlay(alignment: .bottomLeading) {
            DayTagView(text: tag)
                .padding(.leading, 6)
                .padding(.bottom, 28)
        }
    }
}

struct CircleButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .frame(width: 44, height: 44)
                .background(Theme.card, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityShowsLargeContentViewer()
    }
}
