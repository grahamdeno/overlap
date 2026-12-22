import Foundation

/// One of your meetings that includes at least one member of the team on screen.
/// Overlap only sees meetings you're invited to, so this says where teammates are busy with you, never where they're free.
struct SharedMeeting: Identifiable, Hashable {
    let id: String
    /// Calendar text: untrusted, shown only as plain text.
    let title: String
    let start: Date
    let end: Date
    /// Team members in it, in the team's order.
    let memberIDs: [UUID]

    func contains(_ date: Date) -> Bool { start <= date && date < end }
}

enum SharedMeetings {
    /// Your meetings (already without all-day, cancelled and declined ones) that include anyone in `members`.
    /// Members are matched as everywhere else: by email, then by name.
    static func find(in meetings: [Meeting], members: [Person]) -> [SharedMeeting] {
        guard !members.isEmpty else { return [] }
        return meetings.compactMap { m in
            var found = Set<UUID>()
            for a in m.attendees + [m.organizer].compactMap({ $0 }) {
                if let p = Insights.person(for: a, in: members) { found.insert(p.id) }
            }
            guard !found.isEmpty else { return nil }
            let ordered = members.map(\.id).filter { found.contains($0) }
            return SharedMeeting(id: m.id, title: plainTitle(m.title), start: m.start, end: m.end, memberIDs: ordered)
        }
        .sorted { ($0.start, $0.id) < ($1.start, $1.id) }
    }

    /// The meetings going on at `date`.
    static func at(_ date: Date, in list: [SharedMeeting]) -> [SharedMeeting] {
        list.filter { $0.contains(date) }
    }

    /// The first meeting at `date` that includes any of these people.
    static func meeting(at date: Date, with ids: [UUID], in list: [SharedMeeting]) -> SharedMeeting? {
        let wanted = Set(ids)
        return list.first { $0.contains(date) && !wanted.isDisjoint(with: $0.memberIDs) }
    }

    /// A meeting's span on one day's ruler, in minutes from that day's local midnight, clipped to the day.
    static func span(of m: SharedMeeting, onDayStarting dayStart: Date, calendar: Calendar = .current) -> Range<Int>? {
        guard let next = calendar.date(byAdding: .day, value: 1, to: dayStart) else { return nil }
        return span(of: m, from: dayStart, to: next)
    }

    /// A meeting's span within a stretch of the ruler, in elapsed minutes from `from`, clipped to it.
    /// The ruler counts elapsed minutes from today's midnight, so each column starts at today + d × 1440 minutes,
    /// which drifts from local midnight by an hour after a clock change. Placing by elapsed minutes keeps blocks
    /// under the needle.
    static func span(of m: SharedMeeting, from: Date, to: Date) -> Range<Int>? {
        let s = max(m.start, from), e = min(m.end, to)
        guard s < e else { return nil }
        let a = Int((s.timeIntervalSince(from) / 60).rounded(.down))
        let b = Int((e.timeIntervalSince(from) / 60).rounded(.up))
        return a..<max(a + 1, b)
    }

    /// Calendar titles are untrusted: one line of plain text, trimmed, with a sane length.
    static func plainTitle(_ raw: String) -> String {
        let oneLine = raw.components(separatedBy: .newlines).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let t = oneLine.isEmpty ? "Untitled event" : oneLine
        return t.count > 80 ? String(t.prefix(79)) + "…" : t
    }
}
