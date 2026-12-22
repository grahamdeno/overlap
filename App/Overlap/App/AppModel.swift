import EventKit
import Foundation
import Observation
import WidgetKit

/// App state: the people list (saved on this iPhone only) and the meetings read from the calendar.
@MainActor
@Observable
final class AppModel {
    private(set) var people: [Person] = []
    private(set) var teams: [Team] = []
    /// Invitees Graham hid from the picking list, by email or plain name (lowercased).
    private(set) var hidden: Set<String> = []

    /// Bumped when a picture changes, so views showing pictures redraw.
    private(set) var photoVersion = 0
    private(set) var meetings: [Meeting] = []
    /// The last 30 days and next 30, used only to suggest people and their zones.
    private(set) var wideMeetings: [Meeting] = []
    private(set) var calendarStatus: EKAuthorizationStatus = .notDetermined
    /// Your meetings by day (local midnight), read when a day first shows on the ruler. Cleared on calendar changes.
    private(set) var dayMeetings: [Date: [Meeting]] = [:]
    @ObservationIgnored private var dayLoads: Set<Date> = []
    /// Bumped on every refresh, so a day read that started before it is dropped.
    @ObservationIgnored private var dayGeneration = 0
    /// Matching results per day, reused while the day's meetings and the members are unchanged.
    @ObservationIgnored private var sharedMemo: [Date: (raw: [Meeting], members: [UUID], result: [SharedMeeting])] = [:]

    let calendar = CalendarService()
    /// Overlap Pro (more teams, widgets, pictures).
    let store = Purchases()
    var isPro: Bool { store.isPro }
    private let fileURL: URL
    private let teamsURL: URL
    @ObservationIgnored private var observer: NSObjectProtocol?
    @ObservationIgnored private var proObserver: NSObjectProtocol?
    /// A saved file exists but couldn't be read (for example before the iPhone's first unlock). Nothing is written
    /// until it reads, so saved people and teams are never replaced by an empty list.
    @ObservationIgnored private var loadFailed = false

    /// Launched with -OverlapDemo (for App Store screenshots): made-up people, nothing read or saved.
    static let isDemo = ProcessInfo.processInfo.arguments.contains("-OverlapDemo")
    /// With -OverlapDemoTour as well: the clock plays a short tour by itself, for the website clip.
    static let isDemoTour = isDemo && ProcessInfo.processInfo.arguments.contains("-OverlapDemoTour")
    /// With -OverlapDemoShot pacific | copy | team: the clock opens in that state, for App Store screenshots.
    static let demoShot: String? = isDemo ? UserDefaults.standard.string(forKey: "OverlapDemoShot") : nil

    init() {
        let dir = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        fileURL = dir.appendingPathComponent("people.json")
        teamsURL = dir.appendingPathComponent("teams.json")
        if Self.isDemo {
            people = DemoData.people
            teams = DemoData.teams
        } else {
            load()
        }
        calendarStatus = calendar.status
        proObserver = NotificationCenter.default.addObserver(forName: .overlapProChanged, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.updateWidget() }
        }
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: calendar.store,
                                                          queue: .main) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        refresh()
    }

    var isCalendarAuthorized: Bool { calendarStatus == .fullAccess }

    /// Everyone in recent and upcoming invites, for picking team members.
    var inviteCandidates: [InvitePerson] {
        InviteList.candidates(from: wideMeetings, myName: UserDefaults.standard.string(forKey: SettingsKey.myName) ?? "")
    }

    var suggestions: [InviteSuggestion] {
        Suggestions.build(from: wideMeetings, people: people)
    }

    func refresh() {
        guard !Self.isDemo else { return }
        if loadFailed {
            loadFailed = false
            load()
            if !loadFailed { updateWidget() }
        }
        calendarStatus = calendar.status
        dayMeetings = [:]
        dayLoads = []
        sharedMemo = [:]
        dayGeneration += 1
        guard isCalendarAuthorized else {
            meetings = []
            wideMeetings = []
            return
        }
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let dayAfter = cal.date(byAdding: .day, value: 2, to: today) ?? today.addingTimeInterval(2 * 86400)
        meetings = calendar.meetings(from: today, to: dayAfter)
        let back = cal.date(byAdding: .day, value: -30, to: today) ?? today
        let ahead = cal.date(byAdding: .day, value: 30, to: today) ?? today
        wideMeetings = calendar.meetings(from: back, to: ahead)
    }

    /// Writes the selected team's zones for the widgets and asks them to redraw. A copy only; nothing leaves the iPhone.
    func updateWidget() {
        // Never write while the saved files couldn't be read (for example before first unlock): it would blank the widget.
        guard !Self.isDemo, !loadFailed else { return }
        let d = UserDefaults.standard
        let teamID = d.string(forKey: SettingsKey.team) ?? ""
        let team = teams.first { $0.id.uuidString == teamID } ?? teams.first
        let snapshot = WidgetSnapshot.make(teamName: team?.name ?? "", people: team.map { members(of: $0) } ?? [],
                                           myStart: d.object(forKey: SettingsKey.myStart) as? Int ?? 9 * 60,
                                           myEnd: d.object(forKey: SettingsKey.myEnd) as? Int ?? 17 * 60,
                                           use24: d.bool(forKey: SettingsKey.use24), isPro: isPro)
        if snapshot != WidgetSnapshot.load() {
            snapshot.save()
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    /// Your meetings on one day (local midnight to midnight). Read once per day and kept until the calendar changes;
    /// the first call for a day returns nothing and reads it just after, so drawing never waits on the calendar.
    func meetings(onDay day: Date) -> [Meeting] {
        let key = Calendar.current.startOfDay(for: day)
        if Self.isDemo { return DemoData.meetings(onDay: key) }
        guard isCalendarAuthorized else { return [] }
        if let cached = dayMeetings[key] { return cached }
        if !dayLoads.contains(key) {
            dayLoads.insert(key)
            let generation = dayGeneration
            let service = calendar
            let next = Calendar.current.date(byAdding: .day, value: 1, to: key) ?? key.addingTimeInterval(86400)
            // Read off the main thread so sliding never waits; drop the result if the calendar changed meanwhile.
            Task.detached(priority: .userInitiated) { [weak self] in
                let read = service.meetings(from: key, to: next)
                await MainActor.run {
                    guard let self, self.dayGeneration == generation, self.isCalendarAuthorized else { return }
                    self.dayMeetings[key] = read
                }
            }
        }
        return []
    }

    /// Your meetings on a day that include anyone in `members`. Matching is reused until the day or the members change.
    func sharedMeetings(onDay day: Date, members: [Person]) -> [SharedMeeting] {
        let key = Calendar.current.startOfDay(for: day)
        let raw = meetings(onDay: key)
        let ids = members.map(\.id)
        if let memo = sharedMemo[key], memo.members == ids, memo.raw == raw { return memo.result }
        let result = SharedMeetings.find(in: raw, members: members)
        sharedMemo[key] = (raw, ids, result)
        return result
    }

    func refreshAsync() async {
        refresh()
    }

    func requestCalendar() async {
        guard !Self.isDemo else { return }
        _ = await calendar.requestAccess()
        refresh()
    }

    func zoneHint(email: String?, name: String) -> String? {
        Suggestions.zone(for: email, name: name, in: wideMeetings)
    }

    // MARK: People

    func save(_ person: Person) {
        if let i = people.firstIndex(where: { $0.id == person.id }) {
            people[i] = person
        } else {
            people.append(person)
        }
        persist()
    }

    func delete(_ id: UUID) {
        people.removeAll { $0.id == id }
        PhotoStore.remove(id)
        for i in teams.indices { teams[i].memberIDs.removeAll { $0 == id } }
        persist()
        persistTeams()
    }

    func person(_ id: UUID) -> Person? {
        people.first { $0.id == id }
    }

    /// The saved person for an invitee, matched by email, then by name.
    func person(for attendee: Attendee) -> Person? {
        Insights.person(for: attendee, in: people)
    }

    /// The saved person for an invitee, by any of their emails, then by name.
    func person(for invite: InvitePerson) -> Person? {
        InviteList.person(for: invite, in: people)
    }

    // MARK: Hidden invitees

    func isHidden(_ invite: InvitePerson) -> Bool {
        invite.emails.contains { hidden.contains($0.lowercased()) } || hidden.contains(InviteList.nameKey(invite.name))
    }

    func hide(_ invite: InvitePerson) {
        hidden.formUnion(invite.emails.map { $0.lowercased() })
        hidden.insert(InviteList.nameKey(invite.name))
        saveHidden()
    }

    func unhide(_ invite: InvitePerson) {
        hidden.subtract(invite.emails.map { $0.lowercased() })
        hidden.remove(InviteList.nameKey(invite.name))
        saveHidden()
    }

    var hiddenInvites: [InvitePerson] {
        inviteCandidates.filter { isHidden($0) }
    }

    private func saveHidden() {
        UserDefaults.standard.set(Array(hidden).sorted(), forKey: SettingsKey.hiddenInvites)
    }

    /// Repeating meetings with their invitees, for starting a team from a meeting.
    var meetingSeries: [MeetingSeries] {
        InviteList.series(from: wideMeetings, myName: UserDefaults.standard.string(forKey: SettingsKey.myName) ?? "")
    }

    /// Names of the teams a person is on, in team order.
    func teamNames(for id: UUID) -> [String] {
        teams.filter { $0.memberIDs.contains(id) }.map(\.name)
    }

    // MARK: Pictures

    func setPhoto(_ data: Data, for id: UUID) {
        guard !Self.isDemo else { return }
        if PhotoStore.save(data, for: id) { photoVersion += 1 }
    }

    func removePhoto(for id: UUID) {
        PhotoStore.remove(id)
        photoVersion += 1
    }

    // MARK: Teams

    func members(of team: Team) -> [Person] {
        team.memberIDs.compactMap { id in people.first { $0.id == id } }
    }

    func saveTeam(_ team: Team) {
        if let i = teams.firstIndex(where: { $0.id == team.id }) {
            teams[i] = team
        } else {
            teams.append(team)
        }
        persistTeams()
    }

    func moveTeams(from source: IndexSet, to destination: Int) {
        teams = TeamOrder.moved(teams, from: source, to: destination)
        persistTeams()
    }

    func moveTeam(_ id: UUID, by step: Int) {
        teams = TeamOrder.nudged(teams, id: id, by: step)
        persistTeams()
    }

    /// The last team can't be deleted. People stay saved when their team is deleted.
    func deleteTeam(_ id: UUID) {
        guard teams.count > 1 else { return }
        teams.removeAll { $0.id == id }
        persistTeams()
    }

    /// Saves invitees as people (or finds them if already saved) and returns their IDs.
    /// New people have no city yet, so they stay off the clock until placed.
    func addPeople(from invites: [InvitePerson]) -> [UUID] {
        var ids: [UUID] = []
        for a in invites {
            if let found = person(for: a), let i = people.firstIndex(where: { $0.id == found.id }) {
                // Keep every email we now know for them, so future invites match either one.
                for e in a.emails where !people[i].matches(email: e) { people[i].emails.append(e) }
                if people[i].org == nil, let org = a.org {
                    people[i].rank = a.rank
                    people[i].org = org
                    people[i].directoryName = people[i].directoryName ?? a.directoryName
                }
                ids.append(found.id)
            } else {
                let p = Person(name: a.name, city: "", timeZoneID: "", emails: a.emails,
                               rank: a.rank, org: a.org, directoryName: a.directoryName)
                people.append(p)
                ids.append(p.id)
            }
        }
        persist()
        return ids
    }

    private func load() {
        let files = FileManager.default
        if files.fileExists(atPath: fileURL.path) {
            if let data = try? Data(contentsOf: fileURL),
               let list = try? JSONDecoder().decode([Person].self, from: data) {
                people = list
            } else {
                loadFailed = true
            }
        }
        // 0.12: clean up Army address book names saved before ("George A MAJ USARMY ... (USA) Kilgore").
        var cleaned = false
        for i in people.indices where people[i].directoryName == nil {
            if people[i].cleanDirectoryName() { cleaned = true }
        }
        if cleaned && !loadFailed { persist() }
        hidden = Set(UserDefaults.standard.stringArray(forKey: SettingsKey.hiddenInvites) ?? [])
        var saved: [Team]? = nil
        if files.fileExists(atPath: teamsURL.path) {
            if let data = try? Data(contentsOf: teamsURL),
               let list = try? JSONDecoder().decode([Team].self, from: data) {
                saved = list
            } else {
                loadFailed = true
            }
        }
        teams = TeamMigration.teams(existing: saved, people: people)
        if !loadFailed && (saved == nil || saved?.isEmpty == true) { persistTeams() }
    }

    private func persistTeams() {
        defer { updateWidget() }
        guard !Self.isDemo, !loadFailed, let data = try? JSONEncoder().encode(teams) else { return }
        try? data.write(to: teamsURL, options: [.atomic, .completeFileProtection])
    }

    private func persist() {
        defer { updateWidget() }
        guard !Self.isDemo, !loadFailed, let data = try? JSONEncoder().encode(people) else { return }
        try? data.write(to: fileURL, options: [.atomic, .completeFileProtection])
    }
}

/// Your own settings, kept on this iPhone.
enum SettingsKey {
    static let use24 = "use24Hour"
    static let zulu = "showZulu"
    static let myStart = "myWorkStart"
    static let myEnd = "myWorkEnd"
    static let team = "selectedTeamID"
    static let myName = "myName"
    static let hiddenInvites = "hiddenInvites"
    static let appearance = "appearance"
    static let rulerHintShown = "rulerHintShown"
    static let proCached = "proCached"
    static let rulerHand = "rulerHand"
}

/// Which thumb slides the ruler. The needle sits a quarter of the way in from the other side, so the thumb
/// never covers it.
enum RulerHand: String, CaseIterable, Identifiable {
    case right, left
    var id: String { rawValue }
    var label: String { self == .right ? "Right" : "Left" }
    /// Where the needle sits, as a share of the ruler's width from the left.
    var needleFraction: CGFloat { self == .right ? 0.25 : 0.75 }
}

/// Light or dark, chosen in Settings. Match iPhone follows the system setting.
enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: "Match iPhone"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
    var symbol: String {
        switch self {
        case .system: "iphone"
        case .light: "sun.max"
        case .dark: "moon"
        }
    }
    /// 0 = unspecified, 1 = light, 2 = dark (UIUserInterfaceStyle raw values).
    var interfaceStyleRaw: Int {
        switch self {
        case .system: 0
        case .light: 1
        case .dark: 2
        }
    }
}
