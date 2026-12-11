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
    /// What the team calls them, like "Roc" for Roger. Shown everywhere in place of the first name.
    /// Optional so people saved before 0.7 still load.
    var goesBy: String? = nil
    /// From an Army address book name: rank like "MAJ" (optional) and "US Army", "US Army (CTR)" or "US Army (CIV)".
    var rank: String? = nil
    var org: String? = nil
    /// The name exactly as the calendar had it, kept so invites still match after the name is cleaned up.
    var directoryName: String? = nil

    var timeZone: TimeZone { TimeZone(identifier: timeZoneID) ?? .current }

    var firstName: String {
        name.split(separator: " ").first.map(String.init) ?? name
    }

    /// "MAJ George Kilgore, US Army" for Army people, otherwise the name.
    var fullLabel: String {
        let core = (rank.map { "\($0) " } ?? "") + name
        return org.map { "\(core), \($0)" } ?? core
    }

    /// Cleans up an Army address book name in place. Returns false if the name isn't in that format.
    @discardableResult
    mutating func cleanDirectoryName() -> Bool {
        guard let d = DirectoryName.parse(name) else { return false }
        directoryName = name
        name = d.plainName
        rank = d.rank
        org = d.org
        return true
    }

    /// The nickname if there is one, otherwise the first name.
    /// "Tom R.": the nickname or first name, plus the first letter of the last name,
    /// so two Toms on a team can be told apart. A nickname with a space in it is shown as typed.
    var shownName: String {
        let nick = (goesBy ?? "").trimmingCharacters(in: .whitespaces)
        if nick.contains(" ") { return nick }
        let base = nick.isEmpty ? firstName : nick
        return lastInitial.map { "\(base) \($0)." } ?? base
    }

    /// First letter of the last name, or nil for a one-word name.
    var lastInitial: String? {
        let parts = name.split(separator: " ")
        guard parts.count > 1, let first = parts.last?.first, first.isLetter else { return nil }
        return String(first).uppercased()
    }

    var initials: String {
        let parts = name.split(separator: " ").prefix(2)
        let letters = parts.compactMap { $0.first }.map { String($0) }.joined()
        return letters.isEmpty ? "?" : letters.uppercased()
    }

    /// True for this person's name, or the address book name it was cleaned from.
    func matches(name other: String) -> Bool {
        let o = other.lowercased()
        return name.lowercased() == o || directoryName?.lowercased() == o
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
