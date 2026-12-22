import Foundation

/// The pages Settings links to. Opening one hands it to Safari; Overlap itself never connects to anything.
enum AppLinks {
    static let privacy = URL(string: "https://overlap.tangomike.app/privacy")!
    static let support = URL(string: "https://overlap.tangomike.app/support")!
}

/// Made-up people and teams for App Store screenshots (launch with -OverlapDemo). Never saved.
enum DemoData {
    private static func p(_ name: String, _ city: String, _ tz: String) -> Person {
        Person(name: name, city: city, timeZoneID: tz)
    }

    static let people: [Person] = [
        p("Mei Tanaka", "San Francisco", "America/Los_Angeles"),
        p("Dev Patel", "Denver", "America/Denver"),
        p("Ana Ruiz", "Austin", "America/Chicago"),
        p("Sam Kim", "Austin", "America/Chicago"),
        p("Lee Wong", "Chicago", "America/Chicago"),
        p("Joe Diaz", "Madison", "America/Chicago"),
        p("Ava Vance", "Charleston", "America/New_York"),
        p("Mike Moore", "Raleigh", "America/New_York"),
        p("Nina Berg", "Berlin", "Europe/Berlin"),
    ]

    static var teams: [Team] {
        let id = { (name: String) in people.first { $0.name == name }!.id }
        return [
            Team(name: "Platform", memberIDs: ["Mei Tanaka", "Dev Patel", "Ana Ruiz", "Sam Kim", "Lee Wong",
                                                "Joe Diaz", "Ava Vance", "Mike Moore"].map(id)),
            Team(name: "Data", memberIDs: ["Ana Ruiz", "Nina Berg", "Mei Tanaka"].map(id)),
            Team(name: "Design", memberIDs: ["Dev Patel", "Ava Vance"].map(id)),
        ]
    }

    /// Made-up meetings for screenshots, today only: a daily sync, a design review and a data check-in.
    static func meetings(onDay day: Date) -> [Meeting] {
        let cal = Calendar.current
        guard cal.isDateInToday(day) else { return [] }
        func at(_ h: Int, _ m: Int) -> Date { cal.date(byAdding: .minute, value: h * 60 + m, to: day) ?? day }
        func who(_ names: [String]) -> [Attendee] { names.map { Attendee(name: $0, email: nil) } }
        return [
            Meeting(id: "demo-sync", title: "Daily sync", start: at(10, 0), end: at(10, 30),
                    attendees: who(["Mei Tanaka", "Dev Patel", "Ana Ruiz", "Joe Diaz"]), organizer: nil, eventTimeZoneID: nil),
            Meeting(id: "demo-design", title: "Design review", start: at(13, 0), end: at(14, 0),
                    attendees: who(["Ana Ruiz"]), organizer: nil, eventTimeZoneID: nil),
            Meeting(id: "demo-data", title: "Data check-in", start: at(15, 0), end: at(15, 30),
                    attendees: who(["Dev Patel", "Joe Diaz"]), organizer: nil, eventTimeZoneID: nil),
        ]
    }
}
