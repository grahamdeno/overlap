import EventKit
import Foundation
import Observation

/// App state: the people list (saved on this iPhone only) and the meetings read from the calendar.
@MainActor
@Observable
final class AppModel {
    private(set) var people: [Person] = []
    private(set) var meetings: [Meeting] = []
    /// The last 30 days and next 14, used only to suggest people and their zones.
    private(set) var wideMeetings: [Meeting] = []
    private(set) var calendarStatus: EKAuthorizationStatus = .notDetermined

    let calendar = CalendarService()
    private let fileURL: URL
    @ObservationIgnored private var observer: NSObjectProtocol?

    init() {
        let dir = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        fileURL = dir.appendingPathComponent("people.json")
        load()
        calendarStatus = calendar.status
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: calendar.store,
                                                          queue: .main) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        refresh()
    }

    var isCalendarAuthorized: Bool { calendarStatus == .fullAccess }

    var suggestions: [InviteSuggestion] {
        Suggestions.build(from: wideMeetings, people: people)
    }

    func refresh() {
        calendarStatus = calendar.status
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
        let ahead = cal.date(byAdding: .day, value: 14, to: today) ?? today
        wideMeetings = calendar.meetings(from: back, to: ahead)
    }

    func refreshAsync() async {
        refresh()
    }

    func requestCalendar() async {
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
        persist()
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let list = try? JSONDecoder().decode([Person].self, from: data) else { return }
        people = list
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(people) else { return }
        try? data.write(to: fileURL, options: [.atomic, .completeFileProtection])
    }
}

/// Your own settings, kept on this iPhone.
enum SettingsKey {
    static let use24 = "use24Hour"
    static let zulu = "showZulu"
    static let myStart = "myWorkStart"
    static let myEnd = "myWorkEnd"
}
