import EventKit
import Foundation

struct Attendee: Hashable, Identifiable {
    let name: String
    let email: String?
    var id: String { email ?? name.lowercased() }

    var firstName: String {
        name.split(separator: " ").first.map(String.init) ?? name
    }
}

struct Meeting: Identifiable, Hashable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    /// Everyone except you, rooms and resources.
    let attendees: [Attendee]
    let organizer: Attendee?
    /// The time zone the event was created in, when the calendar provides one.
    let eventTimeZoneID: String?
    /// Shared by every meeting in a repeating series; nil for a one-off meeting.
    var seriesID: String? = nil
    /// How the calendar names you in this meeting (it may differ from one calendar address to another).
    var selfNames: [String] = []

    var duration: TimeInterval { end.timeIntervalSince(start) }
}

/// Reads the iPhone's calendars, including Exchange and Google accounts added in Settings.
/// Overlap never saves, edits or removes events from code. The only way an event is added is Apple's own
/// event editor, after the person taps Make the event. CI's privacy guard checks this.
final class CalendarService {
    let store = EKEventStore()

    var status: EKAuthorizationStatus { EKEventStore.authorizationStatus(for: .event) }
    var isAuthorized: Bool { status == .fullAccess }

    func requestAccess() async -> Bool {
        (try? await store.requestFullAccessToEvents()) ?? false
    }

    func meetings(from start: Date, to end: Date) -> [Meeting] {
        guard isAuthorized else { return [] }
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        return store.events(matching: predicate).compactMap { event -> Meeting? in
            guard !event.isAllDay, event.status != .canceled else { return nil }
            if let me = event.attendees?.first(where: { $0.isCurrentUser }), me.participantStatus == .declined {
                return nil
            }
            let people = (event.attendees ?? [])
                .filter { !$0.isCurrentUser && ($0.participantType == .person || $0.participantType == .unknown) }
                .map(Self.attendee)
            var organizer: Attendee? = nil
            if let o = event.organizer, !o.isCurrentUser { organizer = Self.attendee(o) }
            let title = (event.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let id = (event.eventIdentifier ?? event.calendarItemIdentifier) + "@" + String(Int(event.startDate.timeIntervalSince1970))
            return Meeting(id: id,
                           title: title.isEmpty ? "Untitled event" : title,
                           start: event.startDate,
                           end: event.endDate,
                           attendees: Self.unique(people),
                           organizer: organizer,
                           eventTimeZoneID: event.timeZone?.identifier,
                           seriesID: event.hasRecurrenceRules ? event.calendarItemIdentifier : nil,
                           selfNames: (event.attendees ?? []).filter(\.isCurrentUser).compactMap(\.name)
                               + [event.organizer].compactMap { $0 }.filter(\.isCurrentUser).compactMap(\.name))
        }
        .sorted { $0.start < $1.start }
    }

    private static func unique(_ list: [Attendee]) -> [Attendee] {
        var seen = Set<String>()
        return list.filter { seen.insert($0.id).inserted }
    }

    static func attendee(_ p: EKParticipant) -> Attendee {
        var email: String? = nil
        if p.url.scheme?.lowercased() == "mailto" {
            let raw = p.url.absoluteString.replacingOccurrences(of: "mailto:", with: "", options: .caseInsensitive)
            email = (raw.removingPercentEncoding ?? raw).lowercased()
        }
        let name = cleanName(p.name, email: email)
        return Attendee(name: name, email: email)
    }

    /// "Vogt, Lena" becomes "Lena Vogt". A missing name falls back to the email's first part.
    static func cleanName(_ raw: String?, email: String?) -> String {
        var name = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if name.contains("@") { name = "" }
        let parts = name.components(separatedBy: ", ")
        if parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty {
            name = parts[1] + " " + parts[0]
        }
        if name.isEmpty, let email {
            name = email.split(separator: "@").first.map(String.init) ?? email
        }
        return name.isEmpty ? "Someone" : name
    }
}
