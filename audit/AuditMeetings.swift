import Foundation

/// Audit runs only: copied into the app by audit-walk.yml, never on main. Made-up invites, returned only after
/// real calendar permission is granted, because the simulator can't create events with invitees.
enum AuditMeetings {
    static let on = ProcessInfo.processInfo.environment["AUDIT_MEETINGS"] == "1"
    static func make(from start: Date, to end: Date) -> [Meeting] {
        let cal = Calendar.current
        func a(_ n: String) -> Attendee {
            Attendee(name: n, email: n.lowercased().replacingOccurrences(of: " ", with: ".") + "@example.com")
        }
        let all: [(String, String, Int, [String], String, String, Set<Int>)] = [
            ("s1", "Platform Weekly Sync", 10 * 60, ["Mei Tanaka", "Dev Patel", "Ana Ruiz", "Priya Nair", "Jonas Weber", "Sam Kim"], "Mei Tanaka", "America/Los_Angeles", [2, 3, 4, 5, 6]),
            ("s2", "Design review", 13 * 60, ["Ana Ruiz", "Jonas Weber"], "Jonas Weber", "Europe/Berlin", [5]),
            ("s3", "Priya / 1:1", 9 * 60, ["Priya Nair"], "Priya Nair", "Asia/Kolkata", [3]),
        ]
        var out: [Meeting] = []
        var day = cal.startOfDay(for: start)
        while day < end {
            for m in all where m.6.contains(cal.component(.weekday, from: day)) {
                let s = cal.date(byAdding: .minute, value: m.2, to: day)!
                let e = s.addingTimeInterval(1800)
                guard e > start, s < end else { continue }
                out.append(Meeting(id: "\(m.0)@\(Int(s.timeIntervalSince1970))", title: m.1, start: s, end: e,
                                   attendees: m.3.map(a), organizer: a(m.4), eventTimeZoneID: m.5, seriesID: m.0))
            }
            day = cal.date(byAdding: .day, value: 1, to: day)!
        }
        return out.sorted { $0.start < $1.start }
    }
}
