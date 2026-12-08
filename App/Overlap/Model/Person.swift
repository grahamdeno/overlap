import Foundation

/// Someone Graham schedules with. Stored only on this iPhone.
struct Person: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var city: String
    var timeZoneID: String
    var emails: [String] = []
    /// Minutes after midnight, in the person's own time zone.
    var workStart: Int = 9 * 60
    var workEnd: Int = 17 * 60

    var timeZone: TimeZone { TimeZone(identifier: timeZoneID) ?? .current }

    var firstName: String {
        name.split(separator: " ").first.map(String.init) ?? name
    }

    var initials: String {
        let parts = name.split(separator: " ").prefix(2)
        let letters = parts.compactMap { $0.first }.map { String($0) }.joined()
        return letters.isEmpty ? "?" : letters.uppercased()
    }

    func matches(email: String?) -> Bool {
        guard let email = email?.lowercased(), !email.isEmpty else { return false }
        return emails.contains { $0.lowercased() == email }
    }
}

/// Anyone shown on a time row: a placed person, or you.
struct Participant: Identifiable, Hashable {
    let id: String
    let name: String
    let city: String
    let timeZone: TimeZone
    let workStart: Int
    let workEnd: Int
    let isMe: Bool

    init(person: Person) {
        id = person.id.uuidString
        name = person.name
        city = person.city
        timeZone = person.timeZone
        workStart = person.workStart
        workEnd = person.workEnd
        isMe = false
    }

    init(meWorkStart: Int, workEnd: Int) {
        id = "me"
        name = "You"
        city = Cities.displayName(for: TimeZone.current.identifier)
        timeZone = .current
        workStart = meWorkStart
        self.workEnd = workEnd
        isMe = true
    }

    var firstName: String {
        name.split(separator: " ").first.map(String.init) ?? name
    }
}
