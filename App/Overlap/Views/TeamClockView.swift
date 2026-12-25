import SwiftUI
import UIKit

/// The one screen: each time zone's time next to yours, for the team picked at the top.
/// Slide the ruler at the bottom with your thumb and every time moves together. The tint on the ruler
/// is when you and everyone on the team are in working hours (shared hours).
/// Tap a teammate's time to set times in their zone; tap your card to set your own again.
struct TeamClockView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(SettingsKey.use24) private var use24 = false
    @AppStorage(SettingsKey.zulu) private var zulu = false
    @AppStorage(SettingsKey.rulerHand) private var rulerHandRaw = RulerHand.right.rawValue
    private var rulerHand: RulerHand { RulerHand(rawValue: rulerHandRaw) ?? .right }
    @AppStorage(SettingsKey.myStart) private var myStart = 9 * 60
    @AppStorage(SettingsKey.myEnd) private var myEnd = 17 * 60
    @AppStorage(SettingsKey.team) private var selectedTeamID = ""
    @AppStorage(SettingsKey.myName) private var myName = ""
    @AppStorage(SettingsKey.rulerHintShown) private var rulerHintShown = false

    @State private var now = Date()
    @State private var isNow = true
    /// Midnight today. The ruler starts here and runs a year ahead.
    @State private var baseDay = Calendar.current.startOfDay(for: .now)
    @State private var pickingDate = false
    @State private var minutes: Double = TeamClockView.nowMinutes()
    @State private var scrollToken = 0
    @State private var nudgeToken = 0
    @State private var showHint = false
    @State private var editingTeam: Team?
    @State private var setupTeam: Team?
    @State private var addAfterSetup = false
    @State private var reorderingTeams = false
    @State private var addingNew = false
    @State private var settingZones: [UUID]?
    /// Rows tapped open to show each person.
    @State private var expandedRows: Set<String> = []
    @State private var showSettings = false
    @State private var proReason: String?
    @State private var placing: Person?
    /// A meeting tapped on the ruler (or picked with VoiceOver), shown in a sheet.
    @State private var meetingDetail: SharedMeeting?
    /// Starts true only for the App Store screenshot of the copied-times preview.
    @State private var copied = AppModel.demoShot == "copy"
    @State private var copiedText = ""
    /// The time zone you're setting times in, when it isn't yours (tap a teammate's time).
    @State private var referenceZoneID: String?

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

    private var referenceZone: TimeZone? { referenceZoneID.flatMap(TimeZone.init(identifier:)) }

    private func day(_ index: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: index, to: baseDay) ?? baseDay
    }

    /// Where ruler column `index` starts: today's midnight plus index × 1440 elapsed minutes (as the needle counts).
    private func column(_ index: Int) -> Date {
        Calendar.current.date(byAdding: .minute, value: index * 1440, to: baseDay) ?? baseDay
    }

    /// Your meetings with the team that touch `from ..< to`, from the one or two calendar days it covers.
    private func columnMeetings(from: Date, to: Date, members: [Person]) -> [SharedMeeting] {
        let cal = Calendar.current
        var days = [cal.startOfDay(for: from)]
        let last = cal.startOfDay(for: to.addingTimeInterval(-1))
        if last != days[0] { days.append(last) }
        var seen = Set<String>()
        return days.flatMap { model.sharedMeetings(onDay: $0, members: members) }
            .filter { $0.start < to && $0.end > from && seen.insert($0.id).inserted }
    }

    var body: some View {
        let date = shownDate
        let members = currentTeam.map { model.members(of: $0) } ?? []
        let groups = TeamClock.groups(members, at: date)
        let mates = TeamClock.sameTime(members, at: date)
        let unplaced = members.filter { !$0.isPlaced }
        let anyonePlaced = members.contains(where: \.isPlaced)
        let shownDay = Calendar.current.startOfDay(for: date)
        let todayShared = TeamClock.sharedRanges(on: shownDay, people: members, myStart: myStart, myEnd: myEnd)
        let minuteOfShownDay = Calendar.current.dateComponents([.minute], from: shownDay, to: date).minute ?? 0
        let inShared = todayShared.contains { $0.contains(minuteOfShownDay) }
        let refGroupID = referenceGroupID(groups, at: date)
        let refName = referenceZone.map { TeamClock.zoneName($0, at: date) }
        // Your meetings today (the shown day) that include people on this team. Empty without calendar access.
        let dayShared = model.sharedMeetings(onDay: shownDay, members: members)
        let meetingNow = SharedMeetings.at(date, in: dayShared).first

        VStack(spacing: 0) {
            topBar(date: date)
            teamPills
            if !unplaced.isEmpty { needsZone(unplaced) }
            if members.isEmpty {
                Spacer(minLength: 0)
                emptyState
                Spacer(minLength: 0)
            } else {
                // The rows sit right above your card, so every time reads as one column.
                GeometryReader { geo in
                    ScrollView {
                        VStack(spacing: 0) {
                            Spacer(minLength: 0)
                            addSomeone
                            rowsCard(groups, date: date, referenceID: refGroupID, meetings: dayShared)
                        }
                        .frame(minHeight: geo.size.height, alignment: .bottom)
                    }
                    .defaultScrollAnchor(.bottom)
                    .scrollBounceBehavior(.basedOnSize)
                }
            }
            YourCardLine(date: date, now: now, isNow: isNow, mates: mates, clock: clock,
                         myStart: myStart, myEnd: myEnd, inShared: inShared, reference: refName,
                         meeting: meetingNow)
                .contentShape(Rectangle())
                .onTapGesture { if referenceZoneID != nil { setReference(nil) } }
                .contextMenu {
                    ForEach(mates) { p in
                        Button("Edit \(p.shownName)", systemImage: "pencil") { placing = p }
                    }
                }
                .accessibilityActions {
                    if referenceZoneID != nil {
                        Button("Set times in your zone") { setReference(nil) }
                    }
                    ForEach(mates) { p in
                        Button("Edit \(p.shownName)") { placing = p }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
            sharedLine(text: showHint ? "Drag the ruler to try another time"
                       : TeamClock.sharedLine(ranges: todayShared, inShared: inShared, day: shownDay,
                                              minuteOfDay: minuteOfShownDay, clock: clock, anyonePlaced: anyonePlaced),
                       strong: inShared || showHint)
            ThumbRuler(minutes: $minutes, scrollToken: scrollToken, nudgeToken: nudgeToken, use24: use24,
                       valueText: rulerValue(date: date, refName: refName, meeting: meetingNow),
                       nowMinute: isNow ? nil : Int(Self.nowMinutes()),
                       dayTag: { d in d == 0 ? "TODAY" : clock.dayTag(day(d)) },
                       shared: { d in
                           TeamClock.sharedRanges(on: day(d), people: members, myStart: myStart, myEnd: myEnd)
                       },
                       labelOffset: { d in
                           referenceZone.map { TeamClock.offset(of: $0, from: .current, on: day(d)) } ?? 0
                       },
                       meetings: { d in
                           // Column d covers today's midnight + d × 1440 elapsed minutes, the same count the needle uses.
                           let from = column(d), to = column(d + 1)
                           return columnMeetings(from: from, to: to, members: members)
                               .compactMap { SharedMeetings.span(of: $0, from: from, to: to) }
                       },
                       onTapMinute: { m in
                           let tapped = Calendar.current.date(byAdding: .minute, value: Int(m), to: baseDay) ?? baseDay
                           let near = columnMeetings(from: tapped.addingTimeInterval(-600), to: tapped.addingTimeInterval(600),
                                                     members: members)
                           // A short meeting is a thin strip: take the nearest within 10 minutes.
                           meetingDetail = near.first { $0.contains(tapped) }
                               ?? near.min { abs($0.start.timeIntervalSince(tapped)) < abs($1.start.timeIntervalSince(tapped)) }
                       },
                       meetingAction: meetingNow.map { m -> () -> Void in { meetingDetail = m } }) {
                isNow = false
                copied = false
            }
            .overlay(alignment: rulerHand == .left ? .bottomLeading : .bottomTrailing) { copyPreview(groups: groups, date: date) }
            controls(groups: groups, date: date)
        }
        .background(Theme.ground)
        .onChange(of: selectedTeamID) { setReference(nil) }
        // The zone you were setting times in is gone (person moved or deleted): back to your own time.
        .onChange(of: refGroupID == nil) { _, gone in
            if gone && referenceZoneID != nil { setReference(nil) }
        }
        .task {
            // Keep "Now" current while the screen is open.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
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
        .task(id: anyonePlaced) {
            // The first time there's someone on the clock: show once that the ruler moves.
            guard anyonePlaced, !rulerHintShown else { return }
            rulerHintShown = true
            showHint = true
            try? await Task.sleep(for: .milliseconds(700))
            if !reduceMotion { nudgeToken += 1 }
            try? await Task.sleep(for: .seconds(4))
            withAnimation { showHint = false }
        }
        .task {
            // App Store screenshots only (-OverlapDemo -OverlapDemoShot <state>).
            if let shot = AppModel.demoShot {
                try? await Task.sleep(for: .seconds(1))
                switch shot {
                case "pacific":
                    minutes = (minutes / 15).rounded() * 15 + 60
                    isNow = false
                    scrollToken += 1
                    setReference("America/Los_Angeles")
                case "team":
                    editingTeam = currentTeam
                case "pro":
                    proReason = "Add another team"
                default: break
                }
                return
            }
            // Website clip only (-OverlapDemo -OverlapDemoTour): slide three hours ahead, set a time in Pacific, back,
            // then start over, so any stretch of the recording holds one full pass.
            guard AppModel.isDemoTour else { return }
            try? await Task.sleep(for: .seconds(4))
            let start = (minutes / 15).rounded() * 15
            isNow = false
            while !Task.isCancelled {
                minutes = start
                scrollToken += 1
                try? await Task.sleep(for: .seconds(1))
                for _ in 0..<12 {
                    minutes += 15
                    scrollToken += 1
                    try? await Task.sleep(for: .milliseconds(260))
                }
                try? await Task.sleep(for: .seconds(1))
                setReference("America/Los_Angeles")
                try? await Task.sleep(for: .seconds(2.5))
                setReference(nil)
                try? await Task.sleep(for: .seconds(1.2))
            }
        }
        .task(id: copied) {
            guard copied, AppModel.demoShot != "copy" else { return }
            try? await Task.sleep(for: .seconds(2))
            copied = false
        }
        .sheet(item: $editingTeam) { t in
            TeamEditor(team: t) { saved in selectedTeamID = saved.id.uuidString }
        }
        .sheet(item: $setupTeam, onDismiss: {
            if addAfterSetup {
                addAfterSetup = false
                addingNew = true
            }
        }) { t in
            FirstTeamSheet(teamID: t.id, onAddByHand: { addAfterSetup = true }) { saved in
                selectedTeamID = saved.id.uuidString
            }
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .sheet(isPresented: Binding(get: { proReason != nil }, set: { if !$0 { proReason = nil } })) {
            ProSheet(reason: proReason).presentationDetents([.large])
        }
        .onChange(of: selectedTeamID) { model.updateWidget() }
        .onChange(of: use24) { model.updateWidget() }
        .onChange(of: myStart) { model.updateWidget() }
        .onChange(of: myEnd) { model.updateWidget() }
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
        .sheet(item: $meetingDetail) { m in MeetingDetailSheet(meeting: m, clock: clock) }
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

    private func setReference(_ zoneID: String?) {
        if reduceMotion {
            referenceZoneID = zoneID
        } else {
            withAnimation(.easeInOut(duration: 0.2)) { referenceZoneID = zoneID }
        }
        if let zoneID, let tz = TimeZone(identifier: zoneID) {
            AccessibilityNotification.Announcement("Setting \(TeamClock.zoneName(tz, at: shownDate)) time").post()
        }
    }

    /// The row whose zone you're setting times in: the first one at that zone's offset.
    private func referenceGroupID(_ groups: [ZoneGroup], at date: Date) -> String? {
        guard let ref = referenceZone else { return nil }
        let off = TimeMath.offsetMinutes(of: ref, from: .current, at: date)
        return groups.first { $0.offsetMinutes == off }?.id
    }

    private func rulerValue(date: Date, refName: String?, meeting: SharedMeeting?) -> String {
        let inMeeting = meeting.map { ", in your meeting \($0.title)" } ?? ""
        if let ref = referenceZone, let refName {
            return "\(clock.shortDay(date)), \(clock.time(date, in: ref)) \(refName), \(clock.time(date)) your time\(inMeeting)"
        }
        return "\(clock.shortDay(date)), \(clock.time(date))\(inMeeting)"
    }

    // MARK: Parts

    /// One line: the date on the left; teams and settings on the right.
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
            Menu {
                if let t = currentTeam {
                    Button("Edit \(t.name)", systemImage: "pencil") { editingTeam = t }
                }
                Button("New team", systemImage: "plus") {
                    if ProRules.canAddTeam(teamCount: model.teams.count, isPro: model.isPro) {
                        editingTeam = Team(name: "")
                    } else {
                        proReason = "Add another team"
                    }
                }
                if model.teams.count > 1 {
                    Button("Reorder teams", systemImage: "arrow.left.arrow.right") { reorderingTeams = true }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "person.2").font(.system(size: 17, weight: .semibold))
                    Image(systemName: "chevron.down").font(.caption2.weight(.bold))
                }
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 13)
                .frame(minWidth: 44, minHeight: 44)
                .background(Theme.card, in: Capsule())
            }
            .accessibilityLabel("Teams")
            .accessibilityHint("Edit this team, start a new team, or reorder teams")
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
                            Text(t.name)
                                .font(.subheadline.weight(on ? .semibold : .medium))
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
                            Button("Edit \(t.name)", systemImage: "pencil") { editingTeam = t }
                            if model.teams.count > 1 {
                                Button("Reorder teams", systemImage: "arrow.left.arrow.right") { reorderingTeams = true }
                            }
                        }
                        .accessibilityAction(named: "Edit team") { editingTeam = t }
                    }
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
                    .font(.subheadline)
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Text("Set time zones")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.accentDeep)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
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
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
            Text("Start from a meeting you already have, like a daily sync. Everyone invited comes in, and you set their time zones in a few taps.")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
            Button {
                if let t = currentTeam {
                    setupTeam = t
                } else {
                    let t = Team(name: "New team")
                    model.saveTeam(t)
                    setupTeam = t
                }
            } label: {
                Text("Start from a meeting")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.borderedProminent)
            .padding(.top, 4)
            Button { addingNew = true } label: {
                Text("Add someone new")
                    .font(.body.weight(.medium))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
        }
        .padding(20)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .padding(.horizontal, 16)
    }

    /// Adding the next person, in sight above the rows. It scrolls with them, so it never takes room from the times.
    private var addSomeone: some View {
        Button { addingNew = true } label: {
            Label("Add someone new", systemImage: "person.badge.plus")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.accentDeep)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(Theme.accentSoft, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 8)
    }

    private func rowsCard(_ groups: [ZoneGroup], date: Date, referenceID: String?, meetings: [SharedMeeting]) -> some View {
        VStack(spacing: 0) {
            if groups.isEmpty {
                Text("Everyone on this team is at your time.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, minHeight: 60)
            }
            ForEach(Array(groups.enumerated()), id: \.element.id) { i, g in
                if i > 0 { Rectangle().fill(Theme.hair).frame(height: 1).padding(.horizontal, 16) }
                let open = expandedRows.contains(g.id)
                let isRef = g.id == referenceID
                ZoneRowView(group: g, date: date, clock: clock, expanded: open, isReference: isRef,
                            meeting: SharedMeetings.meeting(at: date, with: g.people.map(\.id), in: meetings),
                            onToggle: { toggle(g.id) },
                            onSetReference: { setReference(isRef ? nil : g.timeZone.identifier) },
                            onEdit: { placing = $0 })
            }
        }
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .padding(.horizontal, 16)
        .padding(.vertical, 2)
    }

    private func toggle(_ id: String) {
        if expandedRows.contains(id) { expandedRows.remove(id) } else { expandedRows.insert(id) }
    }

    /// One steady line above the ruler, the same height whether or not it has words.
    private func sharedLine(text: String?, strong: Bool) -> some View {
        Text(text ?? " ")
            .font(.footnote.weight(strong ? .semibold : .regular))
            .foregroundStyle(strong ? Theme.accentDeep : Theme.muted)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, 4)
            .contentTransition(.opacity)
            .accessibilityHidden(text == nil)
    }

    private func controls(groups: [ZoneGroup], date: Date) -> some View {
        HStack(spacing: 10) {
            if !isNow {
                Button {
                    returnToNow()
                } label: {
                    Label("Now", systemImage: "arrow.uturn.backward")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.accentDeep)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .background(Theme.accentSoft, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back to now")
            }
            Spacer()
            Button {
                let text = TeamClock.copyText(at: date, groups: groups, clock: clock, zulu: zulu,
                                              dayLabel: Calendar.current.isDateInToday(date) ? nil : clock.shortDay(date),
                                              myName: myName)
                UIPasteboard.general.string = text
                copiedText = text
                copied = true
                AccessibilityNotification.Announcement("Times copied").post()
            } label: {
                Label(copied ? "Copied" : "Copy times", systemImage: copied ? "checkmark" : "doc.on.doc")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.onAccent)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 44)
                    .background(Theme.accent, in: Capsule())
                    .contentTransition(.opacity)
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.success, trigger: copied) { _, new in new }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
    }

    /// What was copied, briefly, just above the buttons, so you can trust what you're about to paste.
    @ViewBuilder
    private func copyPreview(groups: [ZoneGroup], date: Date) -> some View {
        Group {
            if copied {
                // What was copied, briefly, so you can trust what you're about to paste.
                Text(copiedText.isEmpty
                     ? TeamClock.copyText(at: date, groups: groups, clock: clock, zulu: zulu, myName: myName)
                     : copiedText)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Theme.ink)
                    .lineLimit(8)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(10)
                    // Narrow enough to stay clear of the needle, which sits a quarter in from one side.
                    .frame(maxWidth: 250, alignment: .leading)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 4)
                    .transition(.opacity)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: copied)
    }
}

// MARK: - Colors for the time of day

/// Colors that go with each symbol and word. Off-hours words are colored; working hours stay quiet.
enum MarkStyle {
    static func symbolColor(_ m: ClockMark) -> Color {
        switch m.symbol {
        case "sunrise.fill": return Color(light: 0xC26A1E, dark: 0xF0A860)
        case "sunset.fill": return Color(light: 0x6C58A8, dark: 0xB3A2EA)
        case "moon.fill": return Color(light: 0x34416B, dark: 0xA9B6E6)
        default: return Theme.quietSun
        }
    }
}

// MARK: - Pieces

/// The time, with am/pm smaller. Never faded.
struct TimePill: View {
    let time: String
    let timeSize: CGFloat
    var color: Color = Theme.ink
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let parts = TimePill.split(time)
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(parts.main)
                .font(.system(size: timeSize, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(color)
                .contentTransition(reduceMotion ? .opacity : .numericText())
            if let ap = parts.suffix {
                Text(ap)
                    .font(.system(size: timeSize * 0.5, weight: .medium))
                    .foregroundStyle(Theme.muted)
            }
        }
        .lineLimit(1)
        .fixedSize()
    }

    /// "3:45 pm" -> ("3:45", "pm"); "15:45" -> ("15:45", nil).
    static func split(_ time: String) -> (main: String, suffix: String?) {
        let parts = time.split(separator: " ")
        if parts.count == 2 { return (String(parts[0]), String(parts[1])) }
        return (time, nil)
    }
}

/// The symbol and word under every time: "In hours", "Before hours", "After hours" or "Night", and the day when it differs.
struct StatusLine: View {
    let mark: ClockMark
    var day: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: mark.symbol)
                .font(.footnote)
                .foregroundStyle(MarkStyle.symbolColor(mark))
                .accessibilityHidden(true)
            Text([mark.word, day].compactMap { $0 }.joined(separator: " · "))
                .font(.footnote.weight(mark.isOff ? .semibold : .regular))
                .foregroundStyle(mark.isOff ? Theme.ink : Theme.muted)
                .lineLimit(1)
        }
        .fixedSize()
        // Symbol, word and color change in the same frame as the time, with no animation to fall behind.
        .transaction { $0.animation = nil }
    }
}

/// A time with its status line under it, right-aligned, in a column as wide as the widest time.
struct TimeStack: View {
    let mark: ClockMark
    let time: String
    let widest: String
    let timeSize: CGFloat
    var day: String? = nil
    var emphasized = false

    var body: some View {
        VStack(alignment: .trailing, spacing: 3) {
            ZStack(alignment: .trailing) {
                TimePill(time: widest, timeSize: timeSize).hidden()
                TimePill(time: time, timeSize: timeSize, color: emphasized ? Theme.accentDeep : Theme.ink)
            }
            StatusLine(mark: mark, day: day)
        }
    }
}

/// Gray circle with initials, for anyone without a picture. Gray so color keeps its meaning.
struct Initials: View {
    let text: String
    let size: CGFloat

    var body: some View {
        Text(text)
            .font(.system(size: size * 0.4, weight: .semibold))
            .foregroundStyle(Theme.avatarInk)
            .frame(width: size, height: size)
            .background(Theme.avatar)
    }
}

/// The person's picture if one was added, otherwise their initials.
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

/// A person with their city and a chevron: tap to edit. Shown when a row is open.
struct NameLine: View {
    let person: Person
    @ScaledMetric(relativeTo: .body) private var avatarSize: CGFloat = 28

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Avatar(person: person, size: avatarSize)
            Text(person.shownName)
                .font(.body.weight(.medium))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .layoutPriority(1)
            Spacer(minLength: 8)
            Text(person.city)
                .font(.footnote)
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.control)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

/// One time zone: zone name and names on the left, the time and its status on the right.
/// Tap the row to show each person; tap the time to set times in this zone.
struct ZoneRowView: View {
    @Environment(AppModel.self) private var model
    let group: ZoneGroup
    let date: Date
    let clock: Clock
    let expanded: Bool
    let isReference: Bool
    /// One of your meetings, going on at `date`, that someone in this row is in.
    var meeting: SharedMeeting? = nil
    let onToggle: () -> Void
    let onSetReference: () -> Void
    let onEdit: (Person) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .largeTitle) private var timeSize: CGFloat = 34
    @ScaledMetric(relativeTo: .body) private var avatarSize: CGFloat = 24

    var body: some View {
        let mark = TeamClock.mark(for: group, at: date)
        let shift = TimeMath.dayShift(date, tz: group.timeZone, base: .current)
        let day = shift == 0 ? nil : clock.weekday(date, in: group.timeZone)
        let time = clock.time(date, in: group.timeZone)
        let zone = TeamClock.zoneName(group.timeZone, at: date)
        let size = YourCardLine.cappedTime(timeSize)
        let stack = TimeStack(mark: mark, time: time, widest: clock.time(YourCardLine.widestTime), timeSize: size,
                              day: day, emphasized: isReference)
        let timeButton = Button(action: onSetReference) { stack.contentShape(Rectangle()) }
            .buttonStyle(.plain)
        let left = VStack(alignment: .leading, spacing: 2) {
            if expanded { zoneTitle(zone: zone) } else { names }
            zoneLine(zone: zone)
            if let meeting { MeetingLine(text: "In your meeting: \(meeting.title)") }
        }

        VStack(alignment: .leading, spacing: 0) {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 8) { left; timeButton }
                } else {
                    HStack(alignment: .top, spacing: 10) {
                        left.frame(maxWidth: .infinity, alignment: .leading)
                        timeButton
                    }
                }
            }
            .padding(.vertical, 14)
            .contentShape(Rectangle())
            .onTapGesture(perform: onToggle)
            if expanded {
                VStack(spacing: 0) {
                    ForEach(group.people) { p in
                        Rectangle().fill(Theme.hair).frame(height: 1)
                        Button { onEdit(p) } label: { NameLine(person: p) }
                            .buttonStyle(.plain)
                    }
                }
                .padding(.bottom, 6)
            }
        }
        .padding(.horizontal, 16)
        .background(isReference ? Theme.accentSoft : Color.clear)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(mark: mark, time: time, day: day, zone: zone))
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(expanded ? "Hides each person" : "Shows each person")
        .accessibilityAction { onToggle() }
        .accessibilityActions {
            Button(isReference ? "Set times in your zone" : "Set times in \(zone)") { onSetReference() }
            ForEach(group.people) { p in
                Button("Edit \(p.shownName)") { onEdit(p) }
            }
        }
        .contextMenu {
            Button(isReference ? "Set times in your zone" : "Set times in \(zone)", systemImage: "clock") { onSetReference() }
            ForEach(group.people) { p in
                Button("Edit \(p.shownName)", systemImage: "pencil") { onEdit(p) }
            }
        }
    }

    /// "Pacific · −3h" under the names, quieter than the names.
    private func zoneLine(zone: String) -> some View {
        HStack(spacing: 7) {
            Text(expanded ? TimeMath.offsetLabel(group.offsetMinutes)
                          : "\(zone) · \(TimeMath.offsetLabel(group.offsetMinutes))")
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
            if isReference {
                Text("Setting")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.onAccent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Theme.accent, in: Capsule())
                    .fixedSize()
            }
        }
    }

    /// While the row is open the people are listed below, so the zone takes the top line.
    private func zoneTitle(zone: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(zone)
                .font(.headline)
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
            chevron
        }
    }

    private var chevron: some View {
        Image(systemName: expanded ? "chevron.up" : "chevron.down")
            .font(.caption.weight(.semibold))
            .foregroundStyle(Theme.control)
            .accessibilityHidden(true)
    }

    /// Names on up to two lines, with pictures only for people who have one.
    private var names: some View {
        let _ = model.photoVersion
        let withPhotos = group.people.filter { PhotoStore.image(for: $0.id) != nil }.prefix(3)
        return HStack(alignment: .center, spacing: 8) {
            if !withPhotos.isEmpty {
                HStack(spacing: -6) {
                    ForEach(Array(withPhotos)) { p in
                        Avatar(person: p, size: avatarSize)
                            .overlay(Circle().stroke(Theme.card, lineWidth: 2))
                    }
                }
            }
            (Text(TeamClock.namesSummary(group.people.map(\.shownName)))
                .font(.headline)
                .foregroundColor(Theme.ink)
             + Text("  ")
             + Text(Image(systemName: "chevron.down"))
                .font(.caption.weight(.semibold))
                .foregroundColor(Theme.control))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func spoken(mark: ClockMark, time: String, day: String?, zone: String) -> String {
        let people = group.people.map { "\($0.shownName), \($0.city)" }.joined(separator: ". ")
        let dayPart = day.map { " \($0)" } ?? ""
        let setting = isReference ? " Setting times in this zone." : ""
        let inMeeting = meeting.map { " In your meeting: \($0.title)." } ?? ""
        return "\(people). \(zone), \(TimeMath.offsetWords(group.offsetMinutes)). \(time)\(dayPart), \(mark.spoken).\(setting)\(inMeeting)"
    }
}

/// "In your meeting: Daily sync": a symbol and words, never color alone. Calendar text is shown as plain text.
struct MeetingLine: View {
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Image(systemName: "person.2.fill")
                .font(.caption2)
                .accessibilityHidden(true)
            Text(verbatim: text)
                .font(.footnote.weight(.medium))
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .foregroundStyle(Theme.meetingInk)
        .padding(.top, 2)
    }
}

/// A meeting's details, from a tap on its block: title, time and the team members in it.
struct MeetingDetailSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let meeting: SharedMeeting
    let clock: Clock

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(verbatim: meeting.title)
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                    LabeledContent("Time", value: "\(clock.time(meeting.start)) to \(clock.time(meeting.end))")
                }
                Section {
                    ForEach(meeting.memberIDs, id: \.self) { id in
                        if let p = model.person(id) {
                            LabeledContent(p.shownName, value: clock.time(meeting.start, in: p.timeZone))
                        }
                    }
                } header: {
                    Text("From this team")
                } footer: {
                    Text("Overlap only sees meetings you're invited to.")
                }
            }
            .navigationTitle("Your meeting")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium])
    }
}

/// Your time. "You", your zone and how far from now on the left; the time and its status on the right.
struct YourCardLine: View {
    let date: Date
    let now: Date
    let isNow: Bool
    let mates: [Person]
    let clock: Clock
    let myStart: Int
    let myEnd: Int
    let inShared: Bool
    /// The zone you're setting times in, when it isn't yours.
    var reference: String? = nil
    /// One of your meetings with the team, going on at `date`.
    var meeting: SharedMeeting? = nil
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .largeTitle) private var timeSize: CGFloat = 34
    @ScaledMetric(relativeTo: .title2) private var badgeSize: CGFloat = 24

    /// Times grow with larger text up to a size that still fits a small iPhone.
    static func cappedTime(_ scaled: CGFloat) -> CGFloat { min(scaled, 44) }

    /// 10:45 pm today: two-digit hour, the widest a time gets.
    static var widestTime: Date {
        Calendar.current.date(bySettingHour: 22, minute: 45, second: 0, of: Date()) ?? Date()
    }

    var body: some View {
        let mark = TeamClock.mark(minutes: TimeMath.minutesOfDay(date, in: .current), workStart: myStart, workEnd: myEnd)
        let time = clock.time(date)
        let caption = YourCardLine.caption(date: date, now: now, isNow: isNow, clock: clock, reference: reference)
        let zone = TeamClock.zoneName(.current, at: date)
        let left = VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                Image(systemName: "person.fill")
                    .font(.system(size: badgeSize * 0.45, weight: .semibold))
                    .foregroundStyle(Theme.onAccent)
                    .frame(width: badgeSize, height: badgeSize)
                    .background(Theme.accent, in: Circle())
                    .accessibilityHidden(true)
                Text("You")
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                Text(zone)
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            Text(caption)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.accentDeep)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .contentTransition(.opacity)
            if let meeting {
                MeetingLine(text: YourCardLine.meetingText(meeting))
            }
            if reference != nil {
                Text("Tap here to set your own time")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            } else if !mates.isEmpty {
                (Text("Same time as you: ").foregroundColor(Theme.muted)
                 + Text(TeamClock.namesSummary(mates.map(\.shownName))).foregroundColor(Theme.ink))
                    .font(.footnote)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        let right = TimeStack(mark: mark, time: time, widest: clock.time(YourCardLine.widestTime),
                              timeSize: YourCardLine.cappedTime(timeSize))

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
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(reference == nil ? Theme.accentSoft : Theme.card,
                    in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            if reference != nil {
                RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.accentSoft, lineWidth: 2)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(mark: mark, time: time, caption: caption, zone: zone))
    }

    static func caption(date: Date, now: Date, isNow: Bool, clock: Clock, reference: String? = nil) -> String {
        if let reference { return "Setting \(reference) time" }
        return isNow ? "Now" : TeamClock.whenLabel(date, now: now, clock: clock)
    }

    /// "In Daily sync with 4".
    static func meetingText(_ m: SharedMeeting) -> String {
        "In \(m.title) with \(m.memberIDs.count)"
    }

    private func spoken(mark: ClockMark, time: String, caption: String, zone: String) -> String {
        let others = mates.map(\.shownName).joined(separator: ", ")
        let with = others.isEmpty ? "" : " Same time as you: \(others)."
        let shared = (inShared ? " In shared hours." : "") + (meeting.map { " \(YourCardLine.meetingText($0))." } ?? "")
        return "You. \(caption).\(shared) \(time) \(zone), \(mark.spoken).\(with)"
    }
}

// MARK: - Ruler

/// Lands the ruler on 15-minute steps as you let go, with no second movement.
struct QuarterHourSnap: ScrollTargetBehavior {
    let step: CGFloat

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        target.rect.origin.x = (target.rect.origin.x / step).rounded() * step
    }
}

/// Edge-to-edge ruler for your thumb. The blue needle marks the time; it moves in 15-minute steps.
/// It starts at midnight today and keeps going a year ahead. Shared hours are tinted behind the ticks.
struct ThumbRuler: View {
    /// Minutes from midnight today.
    @Binding var minutes: Double
    let scrollToken: Int
    /// Changes once on first use: the ruler slides a little and back to show that it moves.
    let nudgeToken: Int
    let use24: Bool
    let valueText: String
    /// The current time as minutes from midnight today, marked "now" when you've moved away from it.
    let nowMinute: Int?
    /// The tag for a day, counted from today: "THU 10".
    let dayTag: (Int) -> String
    /// Shared hours on a day, counted from today, as minutes from that midnight.
    let shared: (Int) -> [Range<Int>]
    /// Minutes the hour labels are ahead of your time on a day (0 for your own zone).
    let labelOffset: (Int) -> Int
    /// Your meetings with the team on a day, counted from today, as minutes from that midnight.
    var meetings: (Int) -> [Range<Int>] = { _ in [] }
    /// A tap on the ruler, at this many minutes from midnight today.
    var onTapMinute: (Double) -> Void = { _ in }
    /// VoiceOver: opens the meeting at the needle, when there is one.
    var meetingAction: (() -> Void)? = nil
    let onUserMove: () -> Void

    @State private var position = ScrollPosition(edge: .leading)
    @State private var userScrolling = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(SettingsKey.rulerHand) private var handRaw = RulerHand.right.rawValue
    private var hand: RulerHand { RulerHand(rawValue: handRaw) ?? .right }

    static let perHour: CGFloat = 120
    static let height: CGFloat = 86
    static let days = 366
    private var perMinute: CGFloat { Self.perHour / 60 }
    private var lastMinute: Double { Double(Self.days * 1440 - 15) }

    var body: some View {
        GeometryReader { geo in
            // The needle sits away from the thumb; the content is padded so every minute can reach it.
            let lead = (geo.size.width * hand.needleFraction).rounded()
            let trail = geo.size.width - lead
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 0) {
                    Color.clear.frame(width: lead, height: Self.height)
                    ForEach(0..<Self.days, id: \.self) { d in
                        RulerDay(tag: dayTag(d), use24: use24, isLast: d == Self.days - 1,
                                 shared: shared(d), nowMinute: d == 0 ? nowMinute : nil, labelOffset: labelOffset(d),
                                 meetings: meetings(d))
                            .frame(width: Self.perHour * 24, height: Self.height)
                            .contentShape(Rectangle())
                            .onTapGesture { point in
                                onTapMinute(Double(d * 1440) + Double(point.x / perMinute))
                            }
                    }
                    Color.clear.frame(width: trail, height: Self.height)
                }
            }
            .scrollPosition($position)
            .scrollTargetBehavior(QuarterHourSnap(step: perMinute * 15))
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
            }
            .onAppear { scroll(animated: false) }
            .onChange(of: handRaw) { scroll(animated: false) }
            .onChange(of: scrollToken) { scroll(animated: true) }
            .onChange(of: nudgeToken) { nudge() }
            .overlay(alignment: .topLeading) {
                // The needle, with a round cap so it reads as a handle. It ends above the hour labels.
                VStack(spacing: 0) {
                    Circle().fill(Theme.accent).frame(width: 12, height: 12)
                    Capsule().fill(Theme.accent).frame(width: 4, height: 38).padding(.top, -4)
                }
                .offset(x: lead - 6)
                .allowsHitTesting(false)
            }
            .overlay(alignment: .topLeading) {
                pinnedSharedLabel(needleX: lead)
            }
            .overlay(alignment: .bottomLeading) {
                let day = Int(minutes) / 1440
                if day > 0 {
                    DayTagView(text: dayTag(day))
                        .padding(.leading, 12)
                        .padding(.bottom, 11)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Time")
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
            .accessibilityActions {
                if let meetingAction {
                    Button("Meeting details", action: meetingAction)
                }
            }
        }
        .frame(height: Self.height)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        // One haptic per step: firmer on the hour, a soft tap entering or leaving shared hours, a tick otherwise.
        .sensoryFeedback(trigger: Int(minutes) / 15) { old, new in
            if isLabeledHour(new * 15) { return .impact(weight: .medium, intensity: 0.5) }
            if isShared(old * 15) != isShared(new * 15) { return .impact(weight: .light, intensity: 0.7) }
            return .selection
        }
    }

    /// "Shared hours" at the ruler's left edge while the needle's shared stretch began off screen, so the word
    /// is never cut in half. When the stretch's start is on screen, the day's drawing shows the word there instead.
    @ViewBuilder
    private func pinnedSharedLabel(needleX: CGFloat) -> some View {
        let d = Int(minutes) / 1440
        let m0 = minutes - Double(d * 1440)
        let left = m0 - Double(needleX) / Double(perMinute)
        if let r = shared(d).first(where: { Double($0.lowerBound) < left + 5 / Double(perMinute) && Double($0.upperBound) > left }),
           Double(r.upperBound) - left > 110 / Double(perMinute) {
            Text("Shared hours")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.sharedInk)
                .padding(.leading, 5)
                .padding(.trailing, 4)
                // The band's own color, solid, so the cut-off word underneath doesn't show through.
                .background(ZStack { Theme.ground; Theme.sharedFill })
                .offset(x: 0, y: RulerDay.bandBottom - 14)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    /// On the hour in the zone the labels show (yours, or the one you're setting times in).
    private func isLabeledHour(_ minute: Int) -> Bool {
        let other = minute + labelOffset(minute / 1440)
        return ((other % 60) + 60) % 60 == 0
    }

    private func isShared(_ minute: Int) -> Bool {
        let d = minute / 1440
        let m = minute % 1440
        return shared(d).contains { $0.contains(m) }
    }

    private func step(_ by: Double) {
        let base = by > 0 ? (minutes / 15).rounded(.down) * 15 : (minutes / 15).rounded(.up) * 15
        minutes = min(lastMinute, max(0, base + by))
        onUserMove()
        scroll(animated: false)
    }

    static func hourLabel(_ h: Int, use24: Bool) -> String {
        let hh = ((h % 24) + 24) % 24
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

    /// Slides half an hour ahead and back, without changing the time.
    private func nudge() {
        guard !reduceMotion else { return }
        let x = CGFloat(minutes) * perMinute
        withAnimation(.easeInOut(duration: 0.45)) { position.scrollTo(x: x + perMinute * 30) }
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            withAnimation(.easeInOut(duration: 0.45)) { position.scrollTo(x: x) }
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

/// Where the ruler puts its hour labels when they show another zone's hours.
enum RulerLabels {
    /// Local minutes of the day (0..<1440, in 15-minute steps) where the other zone's hour starts, with that hour.
    static func hours(offset: Int) -> [(minute: Int, hour: Int)] {
        stride(from: 0, to: 1440, by: 15).compactMap { m in
            let other = m + offset
            guard ((other % 60) + 60) % 60 == 0 else { return nil }
            let h = Int((Double(other) / 60).rounded(.down))
            return (m, ((h % 24) + 24) % 24)
        }
    }
}

/// One day of the ruler: shared hours tinted behind the ticks, a label every hour, a tag at midnight,
/// and a "now" ring when you've moved away from now.
struct RulerDay: View {
    let tag: String
    let use24: Bool
    let isLast: Bool
    let shared: [Range<Int>]
    let nowMinute: Int?
    var labelOffset: Int = 0
    /// Your meetings with the team, as minutes from this day's midnight: a violet strip above the ticks.
    var meetings: [Range<Int>] = []

    static let bandTop: CGFloat = 14
    static let bandBottom: CGFloat = 52
    static let labelY: CGFloat = 66

    var body: some View {
        Canvas { ctx, size in
            let perQuarter = size.width / 96
            let perMinute = size.width / 1440
            // Shared hours: a light tint behind the ticks with thin edges.
            for r in shared {
                let rect = CGRect(x: CGFloat(r.lowerBound) * perMinute, y: Self.bandTop,
                                  width: CGFloat(r.count) * perMinute, height: Self.bandBottom - Self.bandTop)
                ctx.fill(Path(rect), with: .color(Theme.sharedFill))
                for x in [rect.minX, rect.maxX] {
                    ctx.fill(Path(CGRect(x: x - 0.5, y: rect.minY, width: 1, height: rect.height)), with: .color(Theme.sharedEdge))
                }
                // Always a word as well as the tint: shorter when the band is narrow. When the band's start has
                // scrolled off to the left, the ruler pins the word to the left edge instead (see ThumbRuler).
                let word = rect.width >= 110 ? "Shared hours" : (rect.width >= 46 ? "Shared" : nil)
                if let word {
                    let label = Text(word).font(.caption2.weight(.semibold)).foregroundStyle(Theme.sharedInk)
                    ctx.draw(label, at: CGPoint(x: rect.minX + 5, y: Self.bandBottom - 7), anchor: .leading)
                }
            }
            // Your meetings with the team: rounded strips just above the band. Touching meetings stay separate.
            for r in meetings {
                let rect = CGRect(x: CGFloat(r.lowerBound) * perMinute + 1, y: 3,
                                  width: max(3, CGFloat(r.count) * perMinute - 2), height: 9)
                ctx.fill(Path(roundedRect: rect, cornerRadius: 3), with: .color(Theme.meetingFill))
            }
            let end = isLast ? 96 : 95
            for q in 0...end {
                let x = max(1, min(size.width - 1, CGFloat(q) * perQuarter))
                let other = q * 15 + labelOffset
                let isHour = ((other % 60) + 60) % 60 == 0
                let isHalf = ((other % 30) + 30) % 30 == 0
                let isMidnight = q % 96 == 0
                let h: CGFloat = isMidnight ? 38 : (isHour ? 24 : (isHalf ? 14 : 6))
                var path = Path()
                path.move(to: CGPoint(x: x, y: Self.bandTop))
                path.addLine(to: CGPoint(x: x, y: Self.bandTop + h))
                let color = isMidnight || isHour ? Theme.tickHour : (isHalf ? Theme.tickHalf : Theme.tickQuarter)
                ctx.stroke(path, with: .color(color), lineWidth: isMidnight ? 2.5 : (isHour ? 1.5 : 1))
            }
            // Hour labels (in the zone you're setting, if it isn't yours). None near midnight: the day's tag sits there.
            for (m, hour) in RulerLabels.hours(offset: labelOffset) where m > 60 {
                let label = Text(ThumbRuler.hourLabel(hour, use24: use24))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.muted)
                ctx.draw(label, at: CGPoint(x: CGFloat(m) * perMinute, y: Self.labelY))
            }
            if let n = nowMinute {
                let cx = CGFloat(n) * perMinute
                let ring = CGRect(x: cx - 5, y: 1, width: 10, height: 10)
                ctx.fill(Path(ellipseIn: ring), with: .color(Theme.ground))
                ctx.stroke(Path(ellipseIn: ring), with: .color(Theme.accent), lineWidth: 2)
                let word = Text("now").font(.caption2.weight(.semibold)).foregroundStyle(Theme.accentDeep)
                // A ground-colored plate so "now" stays readable on top of a meeting strip.
                let resolved = ctx.resolve(word)
                let sz = resolved.measure(in: CGSize(width: 60, height: 20))
                ctx.fill(Path(roundedRect: CGRect(x: cx + 6, y: 6 - sz.height / 2 - 1, width: sz.width + 4, height: sz.height + 2),
                              cornerRadius: 3), with: .color(Theme.ground))
                ctx.draw(resolved, at: CGPoint(x: cx + 8, y: 6), anchor: .leading)
            }
        }
        .overlay(alignment: .bottomLeading) {
            DayTagView(text: tag)
                .padding(.leading, 6)
                .padding(.bottom, 11)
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
