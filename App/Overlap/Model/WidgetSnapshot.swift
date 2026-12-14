import Foundation

/// What the widgets show, written by the app to the shared App Group and read by the widget extension.
/// Only the selected team's zones, names and working hours: a copy, never the app's own saved files.
struct WidgetSnapshot: Codable, Equatable {
    struct Zone: Codable, Equatable {
        var timeZoneID: String
        var workStart: Int
        var workEnd: Int
        var names: [String]
    }

    var teamName: String
    var zones: [Zone]
    var myStart: Int
    var myEnd: Int
    var use24: Bool
    var isPro: Bool

    static let appGroup = "group.com.grahamdeno.overlap"
    static let fileName = "widget.json"

    static var fileURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
            .appendingPathComponent(fileName)
    }

    static func load() -> WidgetSnapshot? {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    func save() {
        guard let url = Self.fileURL, let data = try? JSONEncoder().encode(self) else { return }
        try? data.write(to: url, options: [.atomic])
    }

    /// The team's placed people, one zone per time zone and working hours, farthest from you first.
    static func make(teamName: String, people: [Person], myStart: Int, myEnd: Int, use24: Bool, isPro: Bool,
                     at date: Date = .now, base: TimeZone = .current) -> WidgetSnapshot {
        var order: [String] = []
        var byKey: [String: Zone] = [:]
        for p in people where p.isPlaced {
            let key = "\(p.timeZoneID)|\(p.workStart)|\(p.workEnd)"
            if byKey[key] == nil {
                order.append(key)
                byKey[key] = Zone(timeZoneID: p.timeZoneID, workStart: p.workStart, workEnd: p.workEnd, names: [])
            }
            byKey[key]?.names.append(p.shownName)
        }
        let zones = order.compactMap { byKey[$0] }.sorted { a, b in
            let oa = TimeZone(identifier: a.timeZoneID).map { TimeMath.offsetMinutes(of: $0, from: base, at: date) } ?? 0
            let ob = TimeZone(identifier: b.timeZoneID).map { TimeMath.offsetMinutes(of: $0, from: base, at: date) } ?? 0
            return abs(oa) != abs(ob) ? abs(oa) > abs(ob) : oa > ob
        }
        return WidgetSnapshot(teamName: teamName, zones: zones, myStart: myStart, myEnd: myEnd, use24: use24, isPro: isPro)
    }
}

/// What the free version includes: one team with everything. Overlap Pro adds more teams, widgets and pictures.
enum ProRules {
    static let productID = "com.grahamdeno.overlap.pro"
    static func canAddTeam(teamCount: Int, isPro: Bool) -> Bool { isPro || teamCount < 1 }
}
