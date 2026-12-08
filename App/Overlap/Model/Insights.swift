import Foundation

/// One attendee's time at a meeting.
struct AttendeeTime: Identifiable, Hashable {
    let id: String
    let participant: Participant
    let time: String
    let stage: DayStage
    let dayShift: Int
    let weekday: String
}

struct MeetingInsight {
    let placed: [AttendeeTime]
    let unplaced: [Attendee]
    let message: String
    let isCalm: Bool
    /// A nearby start that fits everyone placed, if the meeting itself doesn't.
    let betterStart: Date?
}

enum Insights {
    static func person(for a: Attendee, in people: [Person]) -> Person? {
        if let email = a.email, let p = people.first(where: { $0.matches(email: email) }) { return p }
        let key = a.name.lowercased()
        return people.first { $0.name.lowercased() == key }
    }

    static func times(at date: Date, for participants: [Participant], clock: Clock) -> [AttendeeTime] {
        participants.map { p in
            AttendeeTime(id: p.id,
                         participant: p,
                         time: clock.time(date, in: p.timeZone),
                         stage: TimeMath.stage(for: p, at: date),
                         dayShift: TimeMath.dayShift(date, tz: p.timeZone, base: .current),
                         weekday: clock.weekday(date, in: p.timeZone))
        }
    }

    static func insight(for m: Meeting, people: [Person], me: Participant, clock: Clock) -> MeetingInsight {
        var placedPeople: [Person] = []
        var unplaced: [Attendee] = []
        for a in m.attendees {
            if let p = person(for: a, in: people) {
                if !placedPeople.contains(p) { placedPeople.append(p) }
            } else {
                unplaced.append(a)
            }
        }
        let participants = placedPeople.map(Participant.init(person:))
        let placed = times(at: m.start, for: participants, clock: clock)

        if placed.isEmpty {
            if unplaced.isEmpty {
                return MeetingInsight(placed: [], unplaced: [], message: "Just you", isCalm: true, betterStart: nil)
            }
            let n = unplaced.count
            return MeetingInsight(placed: [], unplaced: unplaced,
                                  message: n == 1 ? "Place 1 person to see their time" : "Place \(n) people to see their times",
                                  isCalm: true, betterStart: nil)
        }

        let outside = placed.filter { $0.stage.kind != .work }
        var message: String
        if outside.isEmpty {
            message = placed.count == 1 ? "\(placed[0].participant.firstName) is in working hours" : "Everyone is in working hours"
        } else if outside.count == 1 {
            let o = outside[0]
            message = "\(o.participant.firstName) joins at \(o.time)\(dayNote(o)), \(o.stage.phrase)"
        } else {
            let list = outside.prefix(3).map { "\($0.participant.firstName) \($0.time)\(dayNote($0))" }.joined(separator: ", ")
            message = "\(outside.count) outside their hours: \(list)"
        }
        if !unplaced.isEmpty {
            message += unplaced.count == 1 ? ". 1 not placed" : ". \(unplaced.count) not placed"
        }

        var better: Date? = nil
        if !outside.isEmpty {
            better = bestStart(near: m.start, duration: m.duration, participants: participants + [me])
        }
        return MeetingInsight(placed: placed, unplaced: unplaced, message: message, isCalm: outside.isEmpty, betterStart: better)
    }

    private static func dayNote(_ t: AttendeeTime) -> String {
        t.dayShift == 0 ? "" : " \(t.weekday)"
    }

    /// The start time on the same day, in 30-minute steps from 6 am to 8 pm your time, closest to `original`,
    /// where every participant is inside working hours for the whole meeting.
    static func bestStart(near original: Date, duration: TimeInterval, participants: [Participant]) -> Date? {
        let dur = max(duration, 15 * 60)
        var candidates: [Date] = []
        for step in 0...28 {
            let start = TimeMath.date(onDayOf: original, minutes: 6 * 60 + step * 30, in: .current)
            if fits(start: start, duration: dur, participants: participants) { candidates.append(start) }
        }
        return candidates.min { abs($0.timeIntervalSince(original)) < abs($1.timeIntervalSince(original)) }
    }

    static func fits(start: Date, duration: TimeInterval, participants: [Participant]) -> Bool {
        let lastMinute = start.addingTimeInterval(duration - 60)
        return participants.allSatisfy { p in
            TimeMath.stage(for: p, at: start).kind == .work && TimeMath.stage(for: p, at: lastMinute).kind == .work
        }
    }

    /// Text to paste into chat or an invite: one line per person, you first.
    static func copyText(title: String?, at date: Date, participants: [Participant], clock: Clock, zulu: Bool) -> String {
        var lines: [String] = []
        let head = clock.shortDay(date)
        if let title, !title.isEmpty { lines.append("\(title), \(head)") } else { lines.append(head) }
        let sorted = participants.sorted {
            if $0.isMe != $1.isMe { return $0.isMe }
            return $0.timeZone.secondsFromGMT(for: date) < $1.timeZone.secondsFromGMT(for: date)
        }
        for p in sorted {
            let shift = TimeMath.dayShift(date, tz: p.timeZone, base: .current)
            let day = shift == 0 ? "" : " (\(clock.weekday(date, in: p.timeZone)))"
            let who = p.isMe ? "you" : p.firstName
            lines.append("\(clock.time(date, in: p.timeZone))\(day) \(clock.zoneLabel(p.timeZone, at: date)), \(who)")
        }
        if zulu { lines.append(clock.zulu(date)) }
        return lines.joined(separator: "\n")
    }
}

/// People to place, found in your invites, with the zone their own invites were sent in.
struct InviteSuggestion: Identifiable, Hashable {
    let name: String
    let email: String?
    let timeZoneID: String?
    let meetingCount: Int
    var id: String { email ?? name.lowercased() }

    var cityName: String? { timeZoneID.map(Cities.displayName(for:)) }
}

enum Suggestions {
    static func build(from meetings: [Meeting], people: [Person], limit: Int = 12) -> [InviteSuggestion] {
        var counts: [String: (Attendee, Int)] = [:]
        var zones: [String: [String: Int]] = [:]
        for m in meetings {
            for a in m.attendees where Insights.person(for: a, in: people) == nil {
                let entry = counts[a.id] ?? (a, 0)
                counts[a.id] = (entry.0, entry.1 + 1)
            }
            // An invite's own time zone usually is its organizer's. UTC is skipped: some systems send everything in it.
            if let o = m.organizer, let tz = m.eventTimeZoneID, tz != "UTC", tz != "GMT", !tz.hasPrefix("Etc/") {
                zones[o.id, default: [:]][tz, default: 0] += 1
            }
        }
        return counts.values
            .map { entry -> InviteSuggestion in
                let (a, n) = entry
                let tz = zones[a.id]?.max(by: { $0.value < $1.value })?.key
                return InviteSuggestion(name: a.name, email: a.email, timeZoneID: tz, meetingCount: n)
            }
            .sorted { $0.meetingCount != $1.meetingCount ? $0.meetingCount > $1.meetingCount : $0.name < $1.name }
            .prefix(limit)
            .map { $0 }
    }

    static func zone(for email: String?, name: String, in meetings: [Meeting]) -> String? {
        let id = email ?? name.lowercased()
        var tally: [String: Int] = [:]
        for m in meetings {
            guard let o = m.organizer, o.id == id, let tz = m.eventTimeZoneID, tz != "UTC", tz != "GMT" else { continue }
            tally[tz, default: 0] += 1
        }
        return tally.max(by: { $0.value < $1.value })?.key
    }
}

/// Weeks when clocks change on different dates, so the usual gap to someone shifts.
struct ClockChangeNotice: Identifiable, Hashable {
    let id: String
    let text: String
}

enum ClockChanges {
    static func notices(for people: [Person], now: Date = .now, lookAheadDays: Int = 30, clock: Clock) -> [ClockChangeNotice] {
        let me = TimeZone.current
        var byZone: [String: [Person]] = [:]
        for p in people { byZone[p.timeZoneID, default: []].append(p) }
        var out: [ClockChangeNotice] = []
        let cal = TimeMath.calendar(me)
        let today = cal.startOfDay(for: now)
        for (zoneID, group) in byZone {
            guard let tz = TimeZone(identifier: zoneID) else { continue }
            let usual = TimeMath.offsetMinutes(of: tz, from: me, at: now)
            var startDay: Date? = nil
            var endDay: Date? = nil
            var changed = usual
            for d in 1...(lookAheadDays + 60) {
                guard let day = cal.date(byAdding: .day, value: d, to: today)?.addingTimeInterval(12 * 3600) else { continue }
                let off = TimeMath.offsetMinutes(of: tz, from: me, at: day)
                if startDay == nil {
                    if off != usual {
                        if d > lookAheadDays { break }
                        startDay = day
                        changed = off
                    }
                } else if off != changed {
                    endDay = cal.date(byAdding: .day, value: -1, to: day)
                    break
                }
            }
            guard let s = startDay else { continue }
            let city = group.first.map { $0.city } ?? Cities.displayName(for: zoneID)
            let names = group.prefix(2).map { $0.firstName }.joined(separator: " and ")
            let dateF = DateFormatter()
            dateF.locale = Locale(identifier: "en_US_POSIX")
            dateF.dateFormat = "MMM d"
            let gap = TimeMath.offsetWords(changed)
            let was = TimeMath.offsetWords(usual)
            var text: String
            if let e = endDay {
                text = "From \(dateF.string(from: s)) to \(dateF.string(from: e)), \(city) is \(gap), not \(was)."
            } else {
                text = "From \(dateF.string(from: s)), \(city) is \(gap), not \(was)."
            }
            text += " Times with \(names) shift by an hour."
            out.append(ClockChangeNotice(id: zoneID, text: text))
        }
        return out.sorted { $0.text < $1.text }
    }
}

/// A stretch of time on your clock.
struct TimeRange: Hashable {
    let start: Date
    let end: Date
    var minutes: Int { Int(end.timeIntervalSince(start) / 60) }
}

enum Shared {
    /// Where every participant is inside working hours, on your day, in half-hour steps
    /// between `fromMinute` and `toMinute` after your midnight.
    static func ranges(_ participants: [Participant], day: Date, fromMinute: Int = 0, toMinute: Int = 1440,
                       step: Int = 30) -> [TimeRange] {
        guard !participants.isEmpty else { return [] }
        let start = Calendar.current.startOfDay(for: day)
        var out: [TimeRange] = []
        var runStart: Date? = nil
        var m = fromMinute
        while m < toMinute {
            let slot = start.addingTimeInterval(TimeInterval(m * 60))
            let mid = slot.addingTimeInterval(TimeInterval(step * 30))
            let allIn = participants.allSatisfy { TimeMath.stage(for: $0, at: mid).kind == .work }
            if allIn, runStart == nil { runStart = slot }
            if !allIn, let s = runStart {
                out.append(TimeRange(start: s, end: slot))
                runStart = nil
            }
            m += step
        }
        if let s = runStart { out.append(TimeRange(start: s, end: start.addingTimeInterval(TimeInterval(toMinute * 60)))) }
        return out
    }

    /// How many participants are in working hours at a moment.
    static func count(_ participants: [Participant], at date: Date) -> Int {
        participants.filter { TimeMath.stage(for: $0, at: date).kind == .work }.count
    }

    /// "12:00 pm to 5:00 pm" (several ranges joined with "and").
    static func text(_ ranges: [TimeRange], clock: Clock) -> String {
        ranges.map { "\(clock.time($0.start)) to \(clock.time($0.end))" }.joined(separator: " and ")
    }

    /// "5 hours", "1 hour", "2.5 hours", "30 minutes"
    static func length(_ ranges: [TimeRange]) -> String {
        let total = ranges.reduce(0) { $0 + $1.minutes }
        if total < 60 { return "\(total) minutes" }
        if total % 60 == 0 { return total == 60 ? "1 hour" : "\(total / 60) hours" }
        return String(format: "%.1f hours", Double(total) / 60)
    }

    /// 0...1 position of a date between `fromMinute` and `toMinute` of your day.
    static func fraction(_ date: Date, day: Date, fromMinute: Int, toMinute: Int) -> Double {
        let start = Calendar.current.startOfDay(for: day).addingTimeInterval(TimeInterval(fromMinute * 60))
        let f = date.timeIntervalSince(start) / TimeInterval((toMinute - fromMinute) * 60)
        return min(1, max(0, f))
    }
}
