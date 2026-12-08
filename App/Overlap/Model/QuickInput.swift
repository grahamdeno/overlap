import Foundation

/// What the one input field understood.
enum QuickResult: Equatable {
    /// A time typed for someone else: "4pm Lena" means 4:00 pm in Lena's zone.
    case convert(minutes: Int, label: String, timeZoneID: String)
    /// A new person: "Lena Stuttgart".
    case add(name: String, city: City)
    case none
}

/// Reads "Lena Stuttgart", "Lena in Stuttgart", "4pm Lena", "16:00 Seoul" or "9:30 am CET".
/// Typed text is data only. It never runs anything.
enum QuickInput {
    private static let timePattern = try! NSRegularExpression(
        pattern: #"^\s*(\d{1,2})(?::(\d{2}))?\s*(am|pm|a|p)?\s+(?:in\s+|for\s+|at\s+)?(.+?)\s*$"#,
        options: [.caseInsensitive])

    static func parse(_ raw: String, people: [Person]) -> QuickResult {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return .none }

        if let r = parseTime(text, people: people) { return r }

        var tokens = text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard tokens.count >= 2 else { return .none }
        for k in stride(from: min(3, tokens.count - 1), through: 1, by: -1) {
            let cityPart = tokens.suffix(k).joined(separator: " ")
            guard let city = Cities.match(cityPart) else { continue }
            tokens.removeLast(k)
            if tokens.last?.lowercased() == "in" { tokens.removeLast() }
            let name = tokens.joined(separator: " ").trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty, name.rangeOfCharacter(from: .letters) != nil else { return .none }
            return .add(name: name, city: city)
        }
        return .none
    }

    private static func parseTime(_ text: String, people: [Person]) -> QuickResult? {
        let ns = text as NSString
        guard let m = timePattern.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        func group(_ i: Int) -> String? {
            let r = m.range(at: i)
            return r.location == NSNotFound ? nil : ns.substring(with: r)
        }
        guard let hText = group(1), var hour = Int(hText) else { return nil }
        let minute = group(2).flatMap { Int($0) } ?? 0
        guard minute < 60 else { return nil }
        if let suffix = group(3)?.lowercased() {
            guard hour >= 1, hour <= 12 else { return nil }
            let pm = suffix.hasPrefix("p")
            hour = hour % 12 + (pm ? 12 : 0)
        } else {
            guard hour < 24 else { return nil }
            // A bare "4 Lena" in a work context almost always means the afternoon.
            if hour >= 1, hour <= 6, group(2) == nil { hour += 12 }
        }
        guard let target = group(4)?.trimmingCharacters(in: .whitespaces), !target.isEmpty else { return nil }
        let minutes = hour * 60 + minute

        let key = target.lowercased()
        if let p = people.first(where: { $0.name.lowercased() == key })
            ?? people.first(where: { $0.firstName.lowercased() == key })
            ?? people.first(where: { $0.name.lowercased().hasPrefix(key) }) {
            return .convert(minutes: minutes, label: p.firstName, timeZoneID: p.timeZoneID)
        }
        if let city = Cities.match(target) {
            return .convert(minutes: minutes, label: city.name, timeZoneID: city.timeZoneID)
        }
        return nil
    }
}
