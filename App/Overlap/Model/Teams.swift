import Foundation

/// A group of people Graham talks to together. A person can be on more than one team. Stored only on this iPhone.
struct Team: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var memberIDs: [UUID] = []
}

enum TeamOrder {
    /// The list with the items at `source` moved to `destination`, the way a list drag reports it.
    static func moved<T>(_ list: [T], from source: IndexSet, to destination: Int) -> [T] {
        let moving = source.sorted().compactMap { $0 < list.count ? list[$0] : nil }
        var rest = list.enumerated().filter { !source.contains($0.offset) }.map(\.element)
        let shift = source.filter { $0 < destination }.count
        let at = max(0, min(rest.count, destination - shift))
        rest.insert(contentsOf: moving, at: at)
        return rest
    }

    /// Moves one team left (-1) or right (+1). Does nothing at the ends.
    static func nudged(_ teams: [Team], id: UUID, by step: Int) -> [Team] {
        guard let i = teams.firstIndex(where: { $0.id == id }) else { return teams }
        let j = i + step
        guard teams.indices.contains(j) else { return teams }
        var list = teams
        list.swapAt(i, j)
        return list
    }
}

enum TeamMigration {
    static let firstTeamName = "My team"

    /// First launch of 0.6: everyone already saved goes into one team, so no one is lost.
    /// Saved teams are kept as they are.
    static func teams(existing: [Team]?, people: [Person]) -> [Team] {
        if let existing, !existing.isEmpty { return existing }
        return [Team(name: firstTeamName, memberIDs: people.map(\.id))]
    }
}

/// One person found in calendar invites. Emails that clearly belong to the same person are kept together.
struct InvitePerson: Identifiable, Hashable {
    /// Plain name: "George Kilgore".
    var name: String
    var emails: [String]
    var count: Int
    /// From an Army address book name.
    var rank: String? = nil
    var org: String? = nil
    var directoryName: String? = nil

    /// "MAJ George Kilgore, US Army", or the plain name.
    var label: String {
        let core = (rank.map { "\($0) " } ?? "") + name
        return org.map { "\(core), \($0)" } ?? core
    }

    var id: String { emails.first ?? InviteList.nameKey(name) }
}

/// A repeating meeting and everyone invited to it, for starting a team from it.
struct MeetingSeries: Identifiable, Hashable {
    let id: String
    let title: String
    let next: Date
    let people: [InvitePerson]
}

/// People found in calendar invites, for picking team members. Invite text is display data only.
enum InviteList {
    /// Unique attendees and organizers, most frequent first.
    /// - The same email counts once, whatever its case. Without an email, the same name counts once.
    /// - Two different emails are treated as one person only when it is sure: the full name (first and last,
    ///   at least two words) matches exactly, like an @ipta.com and an Army address for the same name.
    ///   One-word names are never merged.
    /// Calendar reading already leaves out the current user.
    static func candidates(from meetings: [Meeting], myName: String = "") -> [InvitePerson] {
        let mine = selfKeys(meetings, myName: myName)
        var byKey: [String: (attendee: Attendee, count: Int)] = [:]
        var order: [String] = []
        for m in meetings {
            var inMeeting = Set<String>()
            for a in m.attendees + [m.organizer].compactMap({ $0 }) {
                if mine.contains(nameKey(DirectoryName.parse(a.name)?.plainName ?? displayName(a.name))) { continue }
                let key = Self.key(a)
                guard inMeeting.insert(key).inserted else { continue }
                if byKey[key] == nil { order.append(key) }
                let entry = byKey[key] ?? (a, 0)
                byKey[key] = (entry.attendee, entry.count + 1)
            }
        }
        // Merge different emails under one full name.
        var people: [InvitePerson] = []
        var byFullName: [String: Int] = [:]
        for key in order {
            guard let entry = byKey[key] else { continue }
            let a = entry.attendee
            let count = entry.count
            let dir = DirectoryName.parse(a.name)
            let plain = dir?.plainName ?? displayName(a.name)
            let full = nameKey(plain)
            let email = a.email.flatMap { $0.isEmpty ? nil : $0.lowercased() }
            if isFullName(full), let i = byFullName[full] {
                if let email, !people[i].emails.contains(email) { people[i].emails.append(email) }
                people[i].count += count
                if let dir, people[i].org == nil {
                    // The Army entry carries rank and branch; keep them for the label.
                    people[i].rank = dir.rank
                    people[i].org = dir.org
                    people[i].directoryName = a.name
                }
                continue
            }
            people.append(InvitePerson(name: plain, emails: email.map { [$0] } ?? [], count: count,
                                       rank: dir?.rank, org: dir?.org, directoryName: dir == nil ? nil : a.name))
            if isFullName(full) { byFullName[full] = people.count - 1 }
        }
        return people.sorted { $0.count != $1.count ? $0.count > $1.count : $0.name < $1.name }
    }

    /// Your own names, so you never show up as someone to add: every name the calendar marks as you
    /// (your work and Army addresses can differ), plus your full name from Settings if it has two words.
    static func selfKeys(_ meetings: [Meeting], myName: String) -> Set<String> {
        var keys = Set<String>()
        for m in meetings {
            for n in m.selfNames where !n.isEmpty {
                keys.insert(nameKey(DirectoryName.parse(n)?.plainName ?? displayName(n)))
            }
        }
        let me = nameKey(myName)
        if isFullName(me) { keys.insert(me) }
        return keys
    }

    /// Repeating meetings, one per series, with everyone invited to any of them. Biggest first.
    static func series(from meetings: [Meeting], myName: String = "") -> [MeetingSeries] {
        var bySeries: [String: [Meeting]] = [:]
        for m in meetings { if let s = m.seriesID { bySeries[s, default: []].append(m) } }
        return bySeries.compactMap { id, list -> MeetingSeries? in
            guard let first = list.sorted(by: { $0.start < $1.start }).first else { return nil }
            let people = candidates(from: list, myName: myName).sorted { $0.name < $1.name }
            guard !people.isEmpty else { return nil }
            let next = list.map(\.start).filter { $0 >= Date() }.min() ?? first.start
            return MeetingSeries(id: id, title: first.title, next: next, people: people)
        }
        .sorted { $0.people.count != $1.people.count ? $0.people.count > $1.people.count : $0.title < $1.title }
    }

    static func key(_ a: Attendee) -> String {
        if let email = a.email?.lowercased(), !email.isEmpty { return email }
        return nameKey(a.name)
    }

    /// "Ruiz, Dana" and "dana  ruiz" both become "dana ruiz". Military rank and middle initials are not removed,
    /// so only names written the same way match.
    static func nameKey(_ name: String) -> String {
        var n = name.trimmingCharacters(in: .whitespaces)
        let parts = n.split(separator: ",", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        if parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty { n = parts[1] + " " + parts[0] }
        return n.lowercased().split(whereSeparator: { $0 == " " }).joined(separator: " ")
    }

    static func isFullName(_ key: String) -> Bool {
        key.split(separator: " ").count >= 2
    }

    /// Shows "Last, First" as "First Last".
    static func displayName(_ name: String) -> String {
        let parts = name.split(separator: ",", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        if parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty { return parts[1] + " " + parts[0] }
        return name.trimmingCharacters(in: .whitespaces)
    }

    /// The saved person for an invitee: any of their emails, then the same name.
    static func person(for invite: InvitePerson, in people: [Person]) -> Person? {
        for email in invite.emails {
            if let p = people.first(where: { $0.matches(email: email) }) { return p }
        }
        let key = nameKey(invite.name)
        return people.first { p in
            nameKey(p.name) == key || (invite.directoryName.map { p.matches(name: $0) } ?? false)
        }
    }

    /// Search by name or email, ignoring case.
    static func filter(_ list: [InvitePerson], _ query: String) -> [InvitePerson] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return list }
        return list.filter { $0.label.lowercased().contains(q) || $0.emails.contains { $0.contains(q) } }
    }
}

/// Working, before hours or after hours. Every status has a word and a symbol.
enum ClockStatus: Hashable {
    case working, before, after

    var word: String {
        switch self {
        case .working: return "In hours"
        case .before: return "Before hours"
        case .after: return "After hours"
        }
    }

    var spoken: String {
        switch self {
        case .working: return "working hours"
        case .before: return "before hours"
        case .after: return "after hours"
        }
    }
}

struct ClockMark: Hashable {
    let status: ClockStatus
    /// sun.max.fill, sunrise.fill, sunset.fill or moon.fill
    let symbol: String

    var isOff: Bool { status != .working }

    /// The word under a time. The small hours (moon) say "Night" rather than "After hours".
    var word: String { symbol == "moon.fill" ? "Night" : status.word }
    var spoken: String { symbol == "moon.fill" ? "night" : status.spoken }
}

/// People in one time zone with the same working hours, shown as one row.
struct ZoneGroup: Identifiable, Hashable {
    let id: String
    let timeZone: TimeZone
    let people: [Person]
    let offsetMinutes: Int
    let workStart: Int
    let workEnd: Int
}

enum TeamClock {
    static func mark(minutes m: Int, workStart: Int, workEnd: Int) -> ClockMark {
        if workStart < workEnd, m >= workStart, m < workEnd {
            return ClockMark(status: .working, symbol: "sun.max.fill")
        }
        if m >= 6 * 60, m < workStart {
            return ClockMark(status: .before, symbol: "sunrise.fill")
        }
        if m >= workEnd, m < 21 * 60 {
            return ClockMark(status: .after, symbol: "sunset.fill")
        }
        return ClockMark(status: .after, symbol: "moon.fill")
    }

    static func mark(for g: ZoneGroup, at date: Date) -> ClockMark {
        mark(minutes: TimeMath.minutesOfDay(date, in: g.timeZone), workStart: g.workStart, workEnd: g.workEnd)
    }

    /// Placed people, grouped by their offset from `base` and their working hours. People at the same time as you
    /// are left out (they show on your card). Zones ahead of you come first, then the nearest behind, then farther.
    static func groups(_ people: [Person], at date: Date, base: TimeZone = .current) -> [ZoneGroup] {
        var order: [String] = []
        var byKey: [String: [Person]] = [:]
        for p in people where p.isPlaced {
            let off = TimeMath.offsetMinutes(of: p.timeZone, from: base, at: date)
            guard off != 0 else { continue }
            let key = "\(off)|\(p.workStart)|\(p.workEnd)"
            if byKey[key] == nil { order.append(key) }
            byKey[key, default: []].append(p)
        }
        return order.compactMap { key -> ZoneGroup? in
            guard let list = byKey[key], let first = list.first else { return nil }
            return ZoneGroup(id: key, timeZone: first.timeZone,
                             people: list.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending },
                             offsetMinutes: TimeMath.offsetMinutes(of: first.timeZone, from: base, at: date),
                             workStart: first.workStart, workEnd: first.workEnd)
        }
        .sorted { a, b in
            // Farthest from you at the top, closest at the bottom next to your card.
            // The same distance ahead and behind: the zone ahead goes higher.
            if abs(a.offsetMinutes) != abs(b.offsetMinutes) { return abs(a.offsetMinutes) > abs(b.offsetMinutes) }
            if a.offsetMinutes != b.offsetMinutes { return a.offsetMinutes > b.offsetMinutes }
            return a.workStart < b.workStart
        }
    }

    /// Placed people at the same time as you.
    static func sameTime(_ people: [Person], at date: Date, base: TimeZone = .current) -> [Person] {
        people.filter { $0.isPlaced && TimeMath.offsetMinutes(of: $0.timeZone, from: base, at: date) == 0 }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// When you and every placed person are all in working hours, as minutes from the start of `day`
    /// (in your time zone), in 15-minute steps. Empty when there's no shared time that day.
    static func sharedRanges(on day: Date, people: [Person], myStart: Int, myEnd: Int,
                             calendar: Calendar = .current) -> [Range<Int>] {
        let placed = people.filter(\.isPlaced)
        guard !placed.isEmpty else { return [] }
        var ranges: [Range<Int>] = []
        var start: Int? = nil
        for step in 0...96 {
            let m = step * 15
            var ok = false
            if step < 96, let d = calendar.date(byAdding: .minute, value: m, to: day) {
                let mine = TimeMath.minutesOfDay(d, in: calendar.timeZone)
                ok = mark(minutes: mine, workStart: myStart, workEnd: myEnd).status == .working
                    && placed.allSatisfy {
                        mark(minutes: TimeMath.minutesOfDay(d, in: $0.timeZone), workStart: $0.workStart,
                             workEnd: $0.workEnd).status == .working
                    }
            }
            if ok, start == nil { start = m }
            if !ok, let s = start {
                ranges.append(s..<m)
                start = nil
            }
        }
        return ranges
    }

    /// How far a picked time is from now: "In 1 hr 15 min", "45 min ago", "Now".
    /// Counted in whole clock minutes, so 11:20:30 to 1:00 pm is "In 1 hr 40 min".
    static func fromNow(_ date: Date, now: Date) -> String {
        let minutes = Int((date.timeIntervalSinceReferenceDate / 60).rounded(.down))
            - Int((now.timeIntervalSinceReferenceDate / 60).rounded(.down))
        if minutes == 0 { return "Now" }
        let h = abs(minutes) / 60
        let m = abs(minutes) % 60
        let span = [h > 0 ? "\(h) hr" : nil, m > 0 ? "\(m) min" : nil].compactMap { $0 }.joined(separator: " ")
        return minutes > 0 ? "In \(span)" : "\(span) ago"
    }

    /// What your card says for a picked time: how far from now on the same day, then "Tomorrow",
    /// "Yesterday", or the date ("Tue, Dec 15").
    static func whenLabel(_ date: Date, now: Date, clock: Clock, calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now),
                                           to: calendar.startOfDay(for: date)).day ?? 0
        switch days {
        case 0: return fromNow(date, now: now)
        case 1: return "Tomorrow"
        case -1: return "Yesterday"
        default: return clock.shortDay(date)
        }
    }

    /// "Central" for America/Chicago, "Central European" for Europe/Berlin.
    static func zoneName(_ tz: TimeZone, at date: Date) -> String {
        let style: NSTimeZone.NameStyle = tz.isDaylightSavingTime(for: date) ? .daylightSaving : .standard
        let generic = tz.localizedName(for: .generic, locale: Locale(identifier: "en_US"))
            ?? tz.localizedName(for: style, locale: Locale(identifier: "en_US"))
            ?? Cities.displayName(for: tz.identifier)
        var name = generic
        for suffix in [" Time", " Standard Time"] where name.hasSuffix(suffix) {
            name = String(name.dropLast(suffix.count))
        }
        return name
    }

    /// The line above the ruler: "Shared hours 12:00 pm to 5:00 pm", "Shared hours until 5:00 pm" while you're in them,
    /// or "No shared hours Thu". Nil when no one on the team has a time zone yet.
    static func sharedLine(ranges: [Range<Int>], inShared: Bool, day: Date, minuteOfDay: Int, clock: Clock,
                           anyonePlaced: Bool, calendar: Calendar = .current) -> String? {
        guard anyonePlaced else { return nil }
        guard !ranges.isEmpty else { return "No shared hours \(clock.weekday(day))" }
        let current = ranges.first { $0.contains(minuteOfDay) }
        let r = current ?? ranges.first { $0.lowerBound > minuteOfDay } ?? ranges[0]
        guard let a = calendar.date(byAdding: .minute, value: r.lowerBound, to: day),
              let b = calendar.date(byAdding: .minute, value: r.upperBound, to: day) else { return nil }
        if inShared && current != nil { return "Shared hours until \(clock.time(b))" }
        return "Shared hours \(clock.time(a)) to \(clock.time(b))"
    }

    /// "Ana R., Sam K. +4": the first `shown` names, then how many more.
    static func namesSummary(_ names: [String], shown: Int = 2) -> String {
        guard names.count > shown else { return names.joined(separator: ", ") }
        return names.prefix(shown).joined(separator: ", ") + " +\(names.count - shown)"
    }

    /// A team name from a meeting title: "D2 Ops Daily Sync" -> "D2 Ops". Words like sync, standup and weekly
    /// are taken off the end; if nothing is left, the whole title is used.
    static func teamName(fromMeeting title: String) -> String {
        let fillers: Set<String> = ["sync", "daily", "weekly", "standup", "stand-up", "stand", "up", "meeting",
                                    "huddle", "check-in", "checkin", "call", "team", "scrum", "touchpoint"]
        var words = title.split(whereSeparator: { $0 == " " }).map(String.init)
        while let last = words.last {
            let w = last.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ":-|·,()"))
            guard w.isEmpty || fillers.contains(w) else { break }
            words.removeLast()
        }
        let name = words.joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " :-|·,"))
        return name.isEmpty ? title.trimmingCharacters(in: .whitespaces) : name
    }

    /// Minutes that `zone` is ahead of `base` at midday on `day` (negative when behind).
    static func offset(of zone: TimeZone, from base: TimeZone, on day: Date, calendar: Calendar = .current) -> Int {
        let noon = calendar.date(byAdding: .hour, value: 12, to: calendar.startOfDay(for: day)) ?? day
        return TimeMath.offsetMinutes(of: zone, from: base, at: noon)
    }

    /// Plain text for Copy: your time first, then each zone with its people.
    static func copyText(at date: Date, groups: [ZoneGroup], clock: Clock, zulu: Bool, dayLabel: String? = nil,
                         myName: String = "") -> String {
        let me = myName.trimmingCharacters(in: .whitespaces)
        var lines = ["\(dayLabel.map { "\($0), " } ?? "")\(clock.time(date)) \(clock.zoneLabel(.current, at: date)): \(me.isEmpty ? "you" : me)"]
        for g in groups {
            let shift = TimeMath.dayShift(date, tz: g.timeZone, base: .current)
            let day = shift == 0 ? "" : " " + clock.weekday(date, in: g.timeZone)
            let names = g.people.map(\.shownName).joined(separator: ", ")
            lines.append("\(clock.time(date, in: g.timeZone))\(day) \(clock.zoneLabel(g.timeZone, at: date)): \(names)")
        }
        if zulu { lines.append(clock.zulu(date)) }
        return lines.joined(separator: "\n")
    }
}

extension Person {
    /// False for someone added from an invite who doesn't have a city yet. They stay off the clock until placed.
    var isPlaced: Bool { !timeZoneID.isEmpty && TimeZone(identifier: timeZoneID) != nil }
}


/// The four US time zones most teammates are in, for one-tap setup.
enum QuickZone: String, CaseIterable, Identifiable {
    case eastern = "America/New_York"
    case central = "America/Chicago"
    case mountain = "America/Denver"
    case pacific = "America/Los_Angeles"

    var id: String { rawValue }
    var label: String {
        switch self {
        case .eastern: return "Eastern"
        case .central: return "Central"
        case .mountain: return "Mountain"
        case .pacific: return "Pacific"
        }
    }

    /// The quick zone that keeps the same clock as `identifier` all year (winter and summer), or nil.
    /// Phoenix, for example, matches none, because it doesn't change its clocks.
    static func matching(_ identifier: String?, year: Int = 2026) -> QuickZone? {
        guard let identifier, let tz = TimeZone(identifier: identifier) else { return nil }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        guard let jan = cal.date(from: DateComponents(year: year, month: 1, day: 15)),
              let jul = cal.date(from: DateComponents(year: year, month: 7, day: 15)) else { return nil }
        return allCases.first { q in
            guard let z = TimeZone(identifier: q.rawValue) else { return false }
            return z.secondsFromGMT(for: jan) == tz.secondsFromGMT(for: jan)
                && z.secondsFromGMT(for: jul) == tz.secondsFromGMT(for: jul)
        }
    }

    /// Puts a person in this zone. The "city" reads as the zone, like "Central time".
    func apply(to person: Person) -> Person {
        var p = person
        p.timeZoneID = rawValue
        p.city = "\(label) time"
        return p
    }
}
