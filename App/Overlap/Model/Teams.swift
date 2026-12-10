import Foundation

/// A group of people Graham talks to together. A person can be on more than one team. Stored only on this iPhone.
struct Team: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var memberIDs: [UUID] = []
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

/// People found in calendar invites, for picking team members. Invite text is display data only.
enum InviteList {
    /// Unique attendees and organizers, most frequent first. The same email counts once, whatever its case;
    /// without an email, the same name counts once. Calendar reading already leaves out the current user.
    static func candidates(from meetings: [Meeting]) -> [Attendee] {
        var counts: [String: (attendee: Attendee, count: Int)] = [:]
        for m in meetings {
            var inMeeting = Set<String>()
            for a in m.attendees + [m.organizer].compactMap({ $0 }) {
                let key = Self.key(a)
                guard inMeeting.insert(key).inserted else { continue }
                let entry = counts[key] ?? (a, 0)
                counts[key] = (entry.attendee, entry.count + 1)
            }
        }
        return counts.values
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.attendee.name < $1.attendee.name }
            .map(\.attendee)
    }

    static func key(_ a: Attendee) -> String {
        if let email = a.email?.lowercased(), !email.isEmpty { return email }
        return a.name.lowercased().trimmingCharacters(in: .whitespaces)
    }
}

/// Working, before hours or after hours. Every status has a word (except working) and a symbol.
enum ClockStatus: Hashable {
    case working, before, after

    var word: String? {
        switch self {
        case .working: return nil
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
            if a.offsetMinutes != b.offsetMinutes { return a.offsetMinutes > b.offsetMinutes }
            return a.workStart < b.workStart
        }
    }

    /// Placed people at the same time as you.
    static func sameTime(_ people: [Person], at date: Date, base: TimeZone = .current) -> [Person] {
        people.filter { $0.isPlaced && TimeMath.offsetMinutes(of: $0.timeZone, from: base, at: date) == 0 }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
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

    /// Plain text for Copy: your time first, then each zone with its people.
    static func copyText(at date: Date, groups: [ZoneGroup], clock: Clock, zulu: Bool) -> String {
        var lines = ["\(clock.time(date)) \(clock.zoneLabel(.current, at: date)) (you)"]
        for g in groups {
            let shift = TimeMath.dayShift(date, tz: g.timeZone, base: .current)
            let day = shift == 0 ? "" : " " + clock.weekday(date, in: g.timeZone)
            let names = g.people.map(\.firstName).joined(separator: ", ")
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
