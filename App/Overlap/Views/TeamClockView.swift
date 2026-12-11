import SwiftUI
import UIKit

/// The one screen: each time zone's time next to yours, for the team picked at the top.
/// Slide the ruler at the bottom with your thumb and every time moves together.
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
    /// The day the ruler starts on (today, or a day picked from the calendar). The ruler runs into the next day too.
    @State private var baseDay = Calendar.current.startOfDay(for: .now)
    @State private var pickingDate = false
    @State private var minutes: Double = TeamClockView.nowMinutes()
    @State private var scrollToken = 0
    @State private var editingTeam: Team?
    @State private var reorderingTeams = false
    /// Compact rows tapped open to show each person's city.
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

    var body: some View {
        let date = shownDate
        let members = currentTeam.map { model.members(of: $0) } ?? []
        let groups = TeamClock.groups(members, at: date)
        let mates = TeamClock.sameTime(members, at: date)
        let unplaced = members.filter { !$0.isPlaced }

        VStack(spacing: 0) {
            // Roomy when the whole team fits; compact (names side by side) when it doesn't;
            // compact with a scrolling list only past that.
            GeometryReader { geo in
                let rowCap = max(80, geo.size.height * 0.24)
                ViewThatFits(in: .vertical) {
                    topArea(.roomy, members: members, groups: groups, mates: mates, unplaced: unplaced, date: date, rowCap: rowCap)
                    topArea(.compact, members: members, groups: groups, mates: mates, unplaced: unplaced, date: date, rowCap: rowCap)
                    topArea(.compactScrolling, members: members, groups: groups, mates: mates, unplaced: unplaced, date: date, rowCap: rowCap)
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
            }
            ThumbRuler(minutes: $minutes, scrollToken: scrollToken, use24: use24,
                       valueText: "\(clock.shortDay(date)), \(clock.time(date))",
                       dayTag: { d in
                           clock.dayTag(Calendar.current.date(byAdding: .day, value: d, to: baseDay) ?? baseDay)
                       }) {
                isNow = false
                copied = false
            }
            .padding(.top, 6)
            controls(groups: groups, date: date)
        }
        .background(Theme.ground)
        .task {
            // Keep "Now" current while the screen is open.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(20))
                let fresh = Date()
                if TimeMath.minutesOfDay(fresh, in: .current) != TimeMath.minutesOfDay(now, in: .current) {
                    let newDay = Calendar.current.startOfDay(for: fresh)
                    if newDay != baseDay {
                        // Past midnight: the ruler starts at the new today; keep a picked time where it was.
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
        .sheet(item: $editingTeam) { t in
            TeamEditor(team: t) { saved in selectedTeamID = saved.id.uuidString }
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .sheet(isPresented: $reorderingTeams) { TeamOrderSheet() }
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
        // The ruler always starts today and runs a year ahead; a picked day is a spot further along it.
        baseDay = Calendar.current.startOfDay(for: now)
        let ahead = Calendar.current.dateComponents([.day], from: baseDay, to: start).day ?? 0
        let clamped = max(0, min(ThumbRuler.days - 1, ahead))
        minutes = Double(clamped * 1440) + (timeOfDay / 15).rounded() * 15
        isNow = false
        copied = false
        scrollToken += 1
    }

    // MARK: Parts

    enum Density { case roomy, compact, compactScrolling }

    private func topArea(_ d: Density, members: [Person], groups: [ZoneGroup], mates: [Person], unplaced: [Person],
                         date: Date, rowCap: CGFloat) -> some View {
        VStack(spacing: 0) {
            if d == .roomy {
                header(count: members.count, date: date)
            } else {
                compactHeader(date: date)
            }
            teamPills
            if !unplaced.isEmpty { needsCity(unplaced) }
            zoneList(groups, date: date, isEmptyTeam: members.isEmpty, density: d, rowCap: rowCap)
            Spacer(minLength: 0).layoutPriority(-1)
            YourCard(date: date, now: now, isNow: isNow, mates: mates, clock: clock, myStart: myStart, myEnd: myEnd,
                     compact: d != .roomy)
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
                .padding(.horizontal, 16)
                .padding(.top, 6)
        }
    }

    private func dateButton(_ date: Date) -> some View {
        // Tap the date to pick any day; the ruler jumps there at the same time of day.
        Button {
            pickingDate = true
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "calendar")
                Text(clock.shortDay(date))
                Image(systemName: "chevron.down").font(.caption2.weight(.bold))
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.accentDeep)
            .padding(.horizontal, 10)
            .frame(minHeight: 30)
            .background(Color.white, in: Capsule())
            .padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Day: \(clock.dayTitle(date))")
        .accessibilityHint("Pick another day")
    }

    /// Big teams: one line for the date and buttons. The highlighted team button names the team.
    private func compactHeader(date: Date) -> some View {
        HStack(spacing: 8) {
            dateButton(date)
            Spacer(minLength: 8)
            CircleButton(symbol: "person.2", label: "Edit team") { editingTeam = currentTeam }
            CircleButton(symbol: "gearshape", label: "Settings") { showSettings = true }
        }
        .padding(.horizontal, 20)
        .padding(.top, 4)
    }

    private func header(count: Int, date: Date) -> some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    dateButton(date)
                    Text(count == 1 ? "1 person" : "\(count) people")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.muted)
                }
                Text(currentTeam?.name ?? "Overlap")
                    .font(.title.weight(.bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            CircleButton(symbol: "person.2", label: "Edit team") { editingTeam = currentTeam }
            CircleButton(symbol: "gearshape", label: "Settings") { showSettings = true }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }

    private var teamPills: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(model.teams.enumerated()), id: \.element.id) { i, t in
                    let on = t.id == currentTeam?.id
                    let last = model.teams.count - 1
                    Button {
                        selectedTeamID = t.id.uuidString
                    } label: {
                        Text("\(t.name) · \(t.memberIDs.count)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(on ? Color.white : Theme.ink)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 36)
                            .background(on ? Theme.accent : Color.white, in: Capsule())
                            .overlay(Capsule().stroke(Theme.line, lineWidth: on ? 0 : 1))
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(t.name), \(t.memberIDs.count) people")
                    .accessibilityAddTraits(on ? .isSelected : [])
                    // Press and hold a team to edit it or change the order.
                    .contextMenu {
                        Button("Edit team", systemImage: "pencil") { editingTeam = t }
                        if i > 0 {
                            Button("Move left", systemImage: "arrow.left") { model.moveTeam(t.id, by: -1) }
                        }
                        if i < last {
                            Button("Move right", systemImage: "arrow.right") { model.moveTeam(t.id, by: 1) }
                        }
                        if model.teams.count > 1 {
                            Button("Reorder teams", systemImage: "arrow.left.arrow.right") { reorderingTeams = true }
                        }
                    }
                    .accessibilityAction(named: "Edit team") { editingTeam = t }
                    .accessibilityAction(named: "Move left") { if i > 0 { model.moveTeam(t.id, by: -1) } }
                    .accessibilityAction(named: "Move right") { if i < last { model.moveTeam(t.id, by: 1) } }
                }
                Button {
                    editingTeam = Team(name: "")
                } label: {
                    Image(systemName: "plus")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.muted)
                        .frame(width: 44, height: 36)
                        .overlay(Capsule().stroke(Theme.line, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("New team")
            }
            .padding(.horizontal, 16)
        }
        .padding(.vertical, 4)
    }

    private func needsCity(_ list: [Person]) -> some View {
        Button {
            placing = list.first
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "mappin.and.ellipse")
                    .foregroundStyle(Theme.muted)
                    .accessibilityHidden(true)
                Text(list.count == 1
                     ? "\(list[0].shownName) needs a city to show on the clock"
                     : "\(list.count) people need a city to show on the clock")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Text("Place")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.accentDeep)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }

    @ViewBuilder
    private func zoneList(_ groups: [ZoneGroup], date: Date, isEmptyTeam: Bool, density: Density, rowCap: CGFloat) -> some View {
        if groups.isEmpty {
            VStack(spacing: 12) {
                Text(isEmptyTeam
                     ? "Add people to see their time next to yours."
                     : "Everyone on this team is at your time.")
                    .font(.body)
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                if isEmptyTeam {
                    Button("Add people") { editingTeam = currentTeam }
                        .buttonStyle(.borderedProminent)
                        .frame(minHeight: 44)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity)
        } else if density == .compactScrolling {
            ScrollView {
                rowsCard(groups, date: date, density: density, rowCap: rowCap)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: .infinity)
        } else {
            rowsCard(groups, date: date, density: density, rowCap: rowCap)
        }
    }

    private func rowsCard(_ groups: [ZoneGroup], date: Date, density: Density, rowCap: CGFloat) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(groups.enumerated()), id: \.element.id) { i, g in
                if i > 0 { Rectangle().fill(Color(hex: 0xEDF0F4)).frame(height: 1) }
                Group {
                    if density == .roomy {
                        // Fewer zones grow taller, up to about the height three rows would have.
                        ZoneRow(group: g, date: date, clock: clock)
                            .frame(maxHeight: rowCap, alignment: .top)
                    } else {
                        ZoneRowCompact(group: g, date: date, clock: clock, expanded: expandedRows.contains(g.id))
                            .onTapGesture {
                                if expandedRows.contains(g.id) { expandedRows.remove(g.id) } else { expandedRows.insert(g.id) }
                            }
                            .accessibilityAction(named: expandedRows.contains(g.id) ? "Hide cities" : "Show cities") {
                                if expandedRows.contains(g.id) { expandedRows.remove(g.id) } else { expandedRows.insert(g.id) }
                            }
                    }
                }
                .contentShape(Rectangle())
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
        .background(Color.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: Theme.ink.opacity(0.07), radius: 1.5, y: 1)
        .padding(.horizontal, 16)
        .padding(.vertical, 2)
    }

    private func controls(groups: [ZoneGroup], date: Date) -> some View {
        HStack {
            Button {
                returnToNow()
            } label: {
                Label("Now", systemImage: "arrow.uturn.backward")
                    .frame(minHeight: 44)
            }
            .disabled(isNow)
            Spacer()
            Button {
                UIPasteboard.general.string = TeamClock.copyText(at: date, groups: groups, clock: clock, zulu: zulu,
                                                                 dayLabel: Calendar.current.isDateInToday(date) ? nil : clock.shortDay(date),
                                                                 myName: myName)
                copied = true
            } label: {
                Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                    .frame(minHeight: 44)
            }
            .sensoryFeedback(.success, trigger: copied) { _, new in new }
        }
        .font(.body.weight(.semibold))
        .padding(.horizontal, 20)
        .padding(.bottom, 4)
    }
}

// MARK: - Rows

/// Colors that go with each symbol. Shades are light so black text stays readable.
enum MarkStyle {
    static func symbolColor(_ m: ClockMark) -> Color {
        switch m.symbol {
        case "sunrise.fill": return Color(hex: 0xC26A1E)
        case "sunset.fill": return Color(hex: 0x6C58A8)
        case "moon.fill": return Color(hex: 0x34416B)
        default: return Color(hex: 0xB7791F)
        }
    }

    static func tint(_ m: ClockMark) -> Color {
        switch m.symbol {
        case "sunrise.fill": return Color(hex: 0xFBEBD9)
        case "sunset.fill": return Color(hex: 0xECE7F6)
        case "moon.fill": return Color(hex: 0xE6E9F2)
        default: return .clear
        }
    }

    /// Off-hours times step back as far as accessibility contrast allows for large text (3:1 on every shade).
    static let offOpacity: Double = 0.5
    static let label = Color(hex: 0x6B7380)
    static let pill = Color(hex: 0xEDEFF2)
}

/// Symbol and time in a pill (shaded only when off hours), with the status word.
/// The pill and the word's space never change size between working, before and after hours,
/// so nothing around the time moves when you slide the ruler.
/// The symbol and the time, in a pill that is shaded and dimmed only off hours. The time is never cut short.
struct TimePill: View {
    let mark: ClockMark
    let time: String
    let timeSize: CGFloat

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: mark.symbol)
                .font(.system(size: timeSize * 0.68, weight: .semibold))
                .foregroundStyle(MarkStyle.symbolColor(mark))
                .frame(width: timeSize * 0.9)
            Text(time)
                .font(.system(size: timeSize, weight: .bold))
                .monospacedDigit()
                .tracking(-0.6)
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .fixedSize()
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(MarkStyle.tint(mark), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .opacity(mark.isOff ? MarkStyle.offOpacity : 1)
    }
}

struct TimeBlock: View {
    let mark: ClockMark
    let time: String
    let day: String?
    let timeSize: CGFloat
    let wordSize: CGFloat
    /// Your card: the word goes to the left of the time, always shown ("Working hours" too).
    var wordBeside = false
    /// Your card only: the small line above the time, like "Now · EST".
    var caption: String? = nil

    /// The time grows with larger text, up to a size that still fits a small iPhone (about 315 points of card).
    static func cappedCardTime(_ scaled: CGFloat) -> CGFloat { min(scaled, 48) }
    static func cappedRowTime(_ scaled: CGFloat) -> CGFloat { min(scaled, 40) }

    var body: some View {
        let note = [mark.status.word, day].compactMap { $0 }.joined(separator: " · ")
        let pill = TimePill(mark: mark, time: time, timeSize: timeSize)

        if wordBeside {
            // Your card, read top to bottom: "IN 46 MIN · EST", then the symbol and big time, then the status word.
            // All three line up on the right with the time; the group sits on the right of the card.
            // The time never shortens; the small lines wrap if they have to.
            VStack(alignment: .trailing, spacing: 4) {
                if let caption {
                    Text(caption.uppercased())
                        .font(.system(size: wordSize * 0.7, weight: .bold))
                        .tracking(1)
                        .foregroundStyle(Theme.accentDeep)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.trailing, 9)
                }
                pill
                Text(note.isEmpty ? "Working hours" : note)
                    .font(.system(size: wordSize * 0.85, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.trailing, 9)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        } else {
            VStack(alignment: .trailing, spacing: 4) {
                pill
                // Always takes the same space; invisible when there is no word.
                Text(note.isEmpty ? "Before hours" : note)
                    .font(.system(size: wordSize, weight: .semibold))
                    .foregroundStyle(Theme.muted)
                    .opacity(note.isEmpty ? 0 : 1)
                    .accessibilityHidden(note.isEmpty)
            }
        }
    }
}

/// "CENTRAL · CST" in small gray capitals, with the hour difference in a gray pill.
struct ZoneLine: View {
    let name: String
    let offset: String?
    @ScaledMetric(relativeTo: .caption) private var size: CGFloat = 11

    var body: some View {
        HStack(spacing: 7) {
            Text(name)
                .textCase(.uppercase)
                .font(.system(size: size, weight: .bold))
                .tracking(1)
                .foregroundStyle(MarkStyle.label)
                .lineLimit(1)
            if let offset {
                Text(offset)
                    .font(.system(size: size + 2, weight: .heavy))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 1)
                    .background(MarkStyle.pill, in: Capsule())
                    .fixedSize()
            }
        }
    }
}

/// Gray circle with initials, for anyone without a picture. Gray so color keeps its meaning.
struct Initials: View {
    let text: String
    let size: CGFloat

    var body: some View {
        Text(text)
            .font(.system(size: size * 0.4, weight: .heavy))
            .foregroundStyle(Color(hex: 0x2E3440))
            .frame(width: size, height: size)
            .background(Color(hex: 0xE3E6EB))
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
        .accessibilityHidden(true)
    }
}

struct NameLine: View {
    let person: Person
    @ScaledMetric(relativeTo: .title3) private var nameSize: CGFloat = 19
    @ScaledMetric(relativeTo: .footnote) private var citySize: CGFloat = 13
    @ScaledMetric(relativeTo: .title3) private var avatarSize: CGFloat = 30

    var body: some View {
        HStack(alignment: .center, spacing: 9) {
            Avatar(person: person, size: avatarSize)
            Text(person.shownName)
                .font(.system(size: nameSize, weight: .heavy))
                .tracking(-0.2)
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .layoutPriority(1)
            Text(person.city)
                .font(.system(size: citySize))
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .frame(minHeight: 36, alignment: .leading)
    }
}

struct ZoneRow: View {
    let group: ZoneGroup
    let date: Date
    let clock: Clock
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .title) private var timeSize: CGFloat = 30
    @ScaledMetric(relativeTo: .callout) private var wordSize: CGFloat = 16

    var body: some View {
        let mark = TeamClock.mark(for: group, at: date)
        let shift = TimeMath.dayShift(date, tz: group.timeZone, base: .current)
        let day = shift == 0 ? nil : clock.weekday(date, in: group.timeZone)
        let time = clock.time(date, in: group.timeZone)
        let zone = "\(TeamClock.zoneName(group.timeZone, at: date)) · \(clock.zoneLabel(group.timeZone, at: date))"
        let offset = TimeMath.offsetLabel(group.offsetMinutes)
        let block = TimeBlock(mark: mark, time: time, day: day, timeSize: TimeBlock.cappedRowTime(timeSize), wordSize: wordSize)

        // Names live in the left column and the time on the right, so the status word under the time
        // never pushes the names down.
        // The time always sits on the right; names and cities give up space first (cities shorten with "…").
        // Only the largest accessibility text sizes stack the time under the zone label.
        Group {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 6) {
                ZoneLine(name: zone, offset: offset)
                block
                ForEach(group.people) { p in NameLine(person: p) }
            }
        } else {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    ZoneLine(name: zone, offset: offset).frame(minHeight: 30, alignment: .center)
                    ForEach(group.people) { p in NameLine(person: p) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                block
                    .fixedSize()
                    .layoutPriority(1)
            }
        }
        }
        .padding(.vertical, 12)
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

/// Big teams: zone and time on one line, names side by side under it. Tap to show each person's city.
struct ZoneRowCompact: View {
    let group: ZoneGroup
    let date: Date
    let clock: Clock
    let expanded: Bool
    @ScaledMetric(relativeTo: .title2) private var timeSize: CGFloat = 28
    @ScaledMetric(relativeTo: .headline) private var nameSize: CGFloat = 17
    @ScaledMetric(relativeTo: .footnote) private var wordSize: CGFloat = 13
    @ScaledMetric(relativeTo: .headline) private var avatarSize: CGFloat = 24

    var body: some View {
        let mark = TeamClock.mark(for: group, at: date)
        let shift = TimeMath.dayShift(date, tz: group.timeZone, base: .current)
        let day = shift == 0 ? nil : clock.weekday(date, in: group.timeZone)
        let time = clock.time(date, in: group.timeZone)
        let zone = "\(TeamClock.zoneName(group.timeZone, at: date)) · \(clock.zoneLabel(group.timeZone, at: date))"
        let note = [mark.status.word, day].compactMap { $0 }.joined(separator: " · ")

        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .center, spacing: 8) {
                ZoneLine(name: zone, offset: TimeMath.offsetLabel(group.offsetMinutes))
                    .frame(maxWidth: .infinity, alignment: .leading)
                TimePill(mark: mark, time: time, timeSize: TimeBlock.cappedRowTime(timeSize))
                    .layoutPriority(1)
            }
            if expanded {
                ForEach(group.people) { p in NameLine(person: p) }
                if !note.isEmpty {
                    Text(note)
                        .font(.system(size: wordSize, weight: .semibold))
                        .foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            } else {
                HStack(alignment: .center, spacing: 8) {
                    HStack(spacing: -7) {
                        ForEach(group.people.prefix(4)) { p in
                            Avatar(person: p, size: avatarSize)
                                .overlay(Circle().stroke(Color.white, lineWidth: 2))
                        }
                    }
                    Text(group.people.map(\.shownName).joined(separator: " · "))
                        .font(.system(size: nameSize, weight: .heavy))
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if !note.isEmpty {
                        Text(note)
                            .font(.system(size: wordSize, weight: .semibold))
                            .foregroundStyle(Theme.muted)
                            .fixedSize()
                    }
                }
            }
        }
        .padding(.vertical, 9)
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

/// Your time, right above the ruler. "You" sits at the top so the card is clearly yours;
/// anyone at your time is listed underneath.
struct YourCard: View {
    let date: Date
    let now: Date
    let isNow: Bool
    let mates: [Person]
    let clock: Clock
    let myStart: Int
    let myEnd: Int
    /// Big teams: You and "Also: …" on the left, the time on the right, and no list of teammates.
    var compact = false
    @ScaledMetric(relativeTo: .largeTitle) private var timeSize: CGFloat = 42
    @ScaledMetric(relativeTo: .callout) private var wordSize: CGFloat = 16
    @ScaledMetric(relativeTo: .title) private var youSize: CGFloat = 22
    @ScaledMetric(relativeTo: .title) private var badgeSize: CGFloat = 28
    @ScaledMetric(relativeTo: .caption) private var labelSize: CGFloat = 11

    var body: some View {
        let mark = TeamClock.mark(minutes: TimeMath.minutesOfDay(date, in: .current), workStart: myStart, workEnd: myEnd)
        let time = clock.time(date)
        let when = isNow ? "Now" : TeamClock.whenLabel(date, now: now, clock: clock)
        let caption = "\(when) · \(clock.zoneLabel(.current, at: date))"
        let block = TimeBlock(mark: mark, time: time, day: nil, timeSize: TimeBlock.cappedCardTime(timeSize),
                              wordSize: wordSize, wordBeside: true,
                              caption: caption)
        let badge = Image(systemName: "person.fill")
            .font(.system(size: badgeSize * 0.45, weight: .semibold))
            .foregroundStyle(Color.white)
            .frame(width: badgeSize, height: badgeSize)
            .background(Theme.accent, in: Circle())
            .accessibilityHidden(true)

        Group {
        if compact {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        badge
                        Text("You")
                            .font(.system(size: youSize, weight: .heavy))
                            .tracking(-0.4)
                            .foregroundStyle(Theme.ink)
                    }
                    if !mates.isEmpty {
                        (Text("Also: ").foregroundColor(Theme.muted)
                         + Text(mates.map(\.shownName).joined(separator: ", ")).bold().foregroundColor(Theme.ink))
                            .font(.footnote)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                TimeBlock(mark: mark, time: time, day: nil, timeSize: TimeBlock.cappedCardTime(timeSize * 0.9),
                          wordSize: wordSize, wordBeside: true, caption: caption)
                    .fixedSize()
            }
        } else {
        VStack(alignment: .leading, spacing: 8) {
            // You on the left and the time block on the same line, so the card stays short.
            // On a narrow screen or with big text, the time block drops under You instead.
            let you = HStack(spacing: 8) {
                badge
                Text("You")
                    .font(.system(size: youSize, weight: .heavy))
                    .tracking(-0.4)
                    .foregroundStyle(Theme.ink)
                    .fixedSize()
            }
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 10) {
                    you
                    Spacer(minLength: 0)
                    block.fixedSize()
                }
                VStack(alignment: .leading, spacing: 8) {
                    you
                    block
                }
            }
            if !mates.isEmpty {
                Rectangle().fill(Color(hex: 0xC9D6F2)).frame(height: 1).padding(.top, 4)
                Text("Also at your time")
                    .textCase(.uppercase)
                    .font(.system(size: labelSize, weight: .bold))
                    .tracking(1)
                    .foregroundStyle(Theme.muted)
                ForEach(mates) { p in NameLine(person: p) }
            }
        }
        }
        }
        .padding(compact ? 12 : 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(mark: mark, time: time))
    }

    private func spoken(mark: ClockMark, time: String) -> String {
        let others = mates.map(\.shownName).joined(separator: ", ")
        let with = others.isEmpty ? "" : " Also at your time: \(others)."
        let when = isNow ? "Now" : TeamClock.whenLabel(date, now: now, clock: clock)
        return "You. \(when), \(time), \(mark.status.spoken).\(with)"
    }
}

// MARK: - Ruler

/// Edge-to-edge ruler for your thumb. The blue line marks your time; it moves in 15-minute steps.
/// It starts at midnight today (no going into the past) and keeps going a year ahead, one day after another.
struct ThumbRuler: View {
    /// Minutes from midnight today.
    @Binding var minutes: Double
    /// Bump to move the ruler to `minutes` (Now, a picked day, or the clock moving on).
    let scrollToken: Int
    let use24: Bool
    let valueText: String
    /// The tag for a day, counted from today: "THU 10", "FRI 11".
    let dayTag: (Int) -> String
    let onUserMove: () -> Void

    @State private var position = ScrollPosition(edge: .leading)
    @State private var userScrolling = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let perHour: CGFloat = 64
    static let height: CGFloat = 78
    static let days = 366
    private var perMinute: CGFloat { Self.perHour / 60 }
    private var lastMinute: Double { Double(Self.days * 1440 - 15) }

    var body: some View {
        GeometryReader { geo in
            let half = geo.size.width / 2
            ScrollView(.horizontal, showsIndicators: false) {
                // One strip per day, drawn only when it is on screen.
                LazyHStack(spacing: 0) {
                    Color.clear.frame(width: half, height: Self.height)
                    ForEach(0..<Self.days, id: \.self) { d in
                        RulerDay(tag: dayTag(d), use24: use24, isLast: d == Self.days - 1)
                            .frame(width: Self.perHour * 24, height: Self.height)
                    }
                    Color.clear.frame(width: half, height: Self.height)
                }
            }
            .scrollPosition($position)
            // With half-width pads, contentOffset.x is the point under the blue line.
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
                Capsule()
                    .fill(Theme.accent)
                    .frame(width: 4, height: 48)
                    .allowsHitTesting(false)
            }
            .overlay(alignment: .bottomLeading) {
                // Once you're past today, the day you're on stays pinned at the left edge.
                let day = Int(minutes) / 1440
                if day > 0 {
                    DayTagView(text: dayTag(day))
                        .padding(.leading, 12)
                        .padding(.bottom, 10)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Time to try. Swipe up or down to move it by 15 minutes.")
            .accessibilityValue(valueText)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: minutes = min(lastMinute, (minutes / 15).rounded(.down) * 15 + 15)
                case .decrement: minutes = max(0, (minutes / 15).rounded(.up) * 15 - 15)
                @unknown default: break
                }
                onUserMove()
                scroll(animated: false)
            }
        }
        .frame(height: Self.height)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .sensoryFeedback(.selection, trigger: Int(minutes) / 60)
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
            .font(.caption2.weight(.heavy))
            .foregroundStyle(Color.white)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 8)
            .frame(height: 18)
            .background(Theme.ink, in: Capsule())
    }
}

/// One day of the ruler: a thick line and tag at midnight, then quarter-hour ticks with labels every two hours.
struct RulerDay: View {
    let tag: String
    let use24: Bool
    let isLast: Bool

    var body: some View {
        Canvas { ctx, size in
            let minor = Color(hex: 0x9AA3B2)
            let perQuarter = size.width / 96
            let end = isLast ? 96 : 95
            for q in 0...end {
                let x = max(1.5, min(size.width - 1.5, CGFloat(q) * perQuarter))
                let isHour = q % 4 == 0
                let isMidnight = q % 96 == 0
                let h: CGFloat = isMidnight ? 44 : (isHour ? 34 : (q % 2 == 0 ? 20 : 13))
                var path = Path()
                path.move(to: CGPoint(x: x, y: isMidnight ? 0 : 6))
                path.addLine(to: CGPoint(x: x, y: isMidnight ? 44 : 6 + h))
                ctx.stroke(path, with: .color(isHour ? Theme.ink : minor), lineWidth: isMidnight ? 3 : (isHour ? 2 : 1))
                if isHour && (q / 4) % 2 == 0 && q > 0 && q < 96 {
                    let label = Text(ThumbRuler.hourLabel(q / 4, use24: use24))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.muted)
                    ctx.draw(label, at: CGPoint(x: x, y: 6 + h + 14))
                }
            }
        }
        .overlay(alignment: .bottomLeading) {
            // The day's tag sits just right of its midnight line.
            DayTagView(text: tag)
                .padding(.leading, 6)
                .padding(.bottom, 10)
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
                .background(Color.white, in: Circle())
                .shadow(color: Theme.ink.opacity(0.08), radius: 1.5, y: 1)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
