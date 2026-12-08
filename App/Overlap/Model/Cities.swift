import Foundation

struct City: Hashable, Identifiable {
    let name: String
    let timeZoneID: String
    var id: String { name + "|" + timeZoneID }
    var timeZone: TimeZone { TimeZone(identifier: timeZoneID) ?? .current }
}

/// Offline city and zone lookup. Common US, European, Middle East and Pacific locations first,
/// then every city in the system's time zone list.
enum Cities {
    static let common: [(String, String)] = [
        // Eastern
        ("Wilmington", "America/New_York"), ("Washington DC", "America/New_York"), ("Arlington", "America/New_York"),
        ("Alexandria", "America/New_York"), ("Fort Bragg", "America/New_York"), ("Fayetteville", "America/New_York"),
        ("Norfolk", "America/New_York"), ("Raleigh", "America/New_York"), ("Charlotte", "America/New_York"),
        ("Atlanta", "America/New_York"), ("Boston", "America/New_York"), ("New York", "America/New_York"),
        ("Philadelphia", "America/New_York"), ("Pittsburgh", "America/New_York"), ("Baltimore", "America/New_York"),
        ("Miami", "America/New_York"), ("Tampa", "America/New_York"), ("Orlando", "America/New_York"),
        ("Columbus", "America/New_York"), ("Fort Gordon", "America/New_York"), ("Augusta", "America/New_York"),
        ("Columbia SC", "America/New_York"), ("Jacksonville", "America/New_York"), ("Detroit", "America/Detroit"),
        // Central
        ("Chicago", "America/Chicago"), ("Dallas", "America/Chicago"), ("Houston", "America/Chicago"),
        ("Austin", "America/Chicago"), ("San Antonio", "America/Chicago"), ("Huntsville", "America/Chicago"),
        ("Killeen", "America/Chicago"), ("Fort Hood", "America/Chicago"), ("Fort Leavenworth", "America/Chicago"),
        ("Kansas City", "America/Chicago"), ("St. Louis", "America/Chicago"), ("Nashville", "America/Chicago"),
        ("New Orleans", "America/Chicago"), ("Minneapolis", "America/Chicago"), ("Oklahoma City", "America/Chicago"),
        ("Omaha", "America/Chicago"), ("Fort Rucker", "America/Chicago"), ("Fort Campbell", "America/Chicago"),
        // Mountain
        ("Denver", "America/Denver"), ("Colorado Springs", "America/Denver"), ("Salt Lake City", "America/Denver"),
        ("Albuquerque", "America/Denver"), ("El Paso", "America/Denver"), ("Fort Bliss", "America/Denver"),
        ("Boise", "America/Boise"), ("Phoenix", "America/Phoenix"), ("Tucson", "America/Phoenix"),
        // Pacific
        ("Seattle", "America/Los_Angeles"), ("Tacoma", "America/Los_Angeles"), ("Portland", "America/Los_Angeles"),
        ("San Francisco", "America/Los_Angeles"), ("San Jose", "America/Los_Angeles"), ("Los Angeles", "America/Los_Angeles"),
        ("San Diego", "America/Los_Angeles"), ("Sacramento", "America/Los_Angeles"), ("Las Vegas", "America/Los_Angeles"),
        ("Monterey", "America/Los_Angeles"),
        // Alaska and Hawaii
        ("Anchorage", "America/Anchorage"), ("Fairbanks", "America/Anchorage"), ("Juneau", "America/Juneau"),
        ("Honolulu", "Pacific/Honolulu"),
        // Europe
        ("London", "Europe/London"), ("Dublin", "Europe/Dublin"), ("Lisbon", "Europe/Lisbon"), ("Paris", "Europe/Paris"),
        ("Brussels", "Europe/Brussels"), ("Mons", "Europe/Brussels"), ("Amsterdam", "Europe/Amsterdam"),
        ("Berlin", "Europe/Berlin"), ("Stuttgart", "Europe/Berlin"), ("Wiesbaden", "Europe/Berlin"),
        ("Kaiserslautern", "Europe/Berlin"), ("Ramstein", "Europe/Berlin"), ("Grafenwoehr", "Europe/Berlin"),
        ("Vilseck", "Europe/Berlin"), ("Frankfurt", "Europe/Berlin"), ("Munich", "Europe/Berlin"),
        ("Vicenza", "Europe/Rome"), ("Naples", "Europe/Rome"), ("Rome", "Europe/Rome"), ("Madrid", "Europe/Madrid"),
        ("Rota", "Europe/Madrid"), ("Warsaw", "Europe/Warsaw"), ("Poznan", "Europe/Warsaw"), ("Vilnius", "Europe/Vilnius"),
        ("Riga", "Europe/Riga"), ("Tallinn", "Europe/Tallinn"), ("Bucharest", "Europe/Bucharest"),
        ("Sofia", "Europe/Sofia"), ("Athens", "Europe/Athens"), ("Helsinki", "Europe/Helsinki"),
        ("Stockholm", "Europe/Stockholm"), ("Oslo", "Europe/Oslo"), ("Copenhagen", "Europe/Copenhagen"),
        ("Zurich", "Europe/Zurich"), ("Vienna", "Europe/Vienna"), ("Prague", "Europe/Prague"), ("Kyiv", "Europe/Kyiv"),
        ("Istanbul", "Europe/Istanbul"),
        // Middle East and Africa
        ("Kuwait City", "Asia/Kuwait"), ("Camp Arifjan", "Asia/Kuwait"), ("Doha", "Asia/Qatar"),
        ("Al Udeid", "Asia/Qatar"), ("Bahrain", "Asia/Bahrain"), ("Manama", "Asia/Bahrain"), ("Riyadh", "Asia/Riyadh"),
        ("Dubai", "Asia/Dubai"), ("Abu Dhabi", "Asia/Dubai"), ("Baghdad", "Asia/Baghdad"), ("Amman", "Asia/Amman"),
        ("Tel Aviv", "Asia/Jerusalem"), ("Cairo", "Africa/Cairo"), ("Djibouti", "Africa/Djibouti"),
        ("Nairobi", "Africa/Nairobi"), ("Johannesburg", "Africa/Johannesburg"),
        // Asia and Pacific
        ("Seoul", "Asia/Seoul"), ("Pyeongtaek", "Asia/Seoul"), ("Camp Humphreys", "Asia/Seoul"), ("Tokyo", "Asia/Tokyo"),
        ("Okinawa", "Asia/Tokyo"), ("Yokosuka", "Asia/Tokyo"), ("Guam", "Pacific/Guam"), ("Manila", "Asia/Manila"),
        ("Singapore", "Asia/Singapore"), ("Hong Kong", "Asia/Hong_Kong"), ("Taipei", "Asia/Taipei"),
        ("Beijing", "Asia/Shanghai"), ("Shanghai", "Asia/Shanghai"), ("Bengaluru", "Asia/Kolkata"),
        ("Bangalore", "Asia/Kolkata"), ("Hyderabad", "Asia/Kolkata"), ("Mumbai", "Asia/Kolkata"), ("Delhi", "Asia/Kolkata"),
        ("Sydney", "Australia/Sydney"), ("Melbourne", "Australia/Melbourne"), ("Darwin", "Australia/Darwin"),
        ("Perth", "Australia/Perth"), ("Auckland", "Pacific/Auckland"),
    ]

    /// Zone names and abbreviations people type.
    static let codes: [String: (String, String)] = [
        "et": ("Eastern Time", "America/New_York"), "est": ("Eastern Time", "America/New_York"),
        "edt": ("Eastern Time", "America/New_York"), "eastern": ("Eastern Time", "America/New_York"),
        "ct": ("Central Time", "America/Chicago"), "cst": ("Central Time", "America/Chicago"),
        "cdt": ("Central Time", "America/Chicago"), "central": ("Central Time", "America/Chicago"),
        "mt": ("Mountain Time", "America/Denver"), "mst": ("Mountain Time", "America/Denver"),
        "mdt": ("Mountain Time", "America/Denver"), "mountain": ("Mountain Time", "America/Denver"),
        "pt": ("Pacific Time", "America/Los_Angeles"), "pst": ("Pacific Time", "America/Los_Angeles"),
        "pdt": ("Pacific Time", "America/Los_Angeles"), "pacific": ("Pacific Time", "America/Los_Angeles"),
        "akst": ("Alaska Time", "America/Anchorage"), "alaska": ("Alaska Time", "America/Anchorage"),
        "hst": ("Hawaii Time", "Pacific/Honolulu"), "hawaii": ("Hawaii Time", "Pacific/Honolulu"),
        "utc": ("UTC", "UTC"), "gmt": ("UTC", "UTC"), "zulu": ("UTC", "UTC"), "z": ("UTC", "UTC"),
        "cet": ("Central European Time", "Europe/Berlin"), "cest": ("Central European Time", "Europe/Berlin"),
        "kst": ("Korea Time", "Asia/Seoul"), "jst": ("Japan Time", "Asia/Tokyo"),
        "ist": ("India Time", "Asia/Kolkata"), "uk": ("London", "Europe/London"),
    ]

    static let all: [City] = {
        var seen = Set<String>()
        var out: [City] = []
        for (name, tz) in common where TimeZone(identifier: tz) != nil {
            if seen.insert(name.lowercased()).inserted { out.append(City(name: name, timeZoneID: tz)) }
        }
        for id in TimeZone.knownTimeZoneIdentifiers {
            let parts = id.split(separator: "/")
            guard parts.count >= 2, let last = parts.last else { continue }
            if id.hasPrefix("Etc/") || id.hasPrefix("SystemV") { continue }
            let name = last.replacingOccurrences(of: "_", with: " ")
            if seen.insert(name.lowercased()).inserted { out.append(City(name: name, timeZoneID: id)) }
        }
        return out
    }()

    private static func normalize(_ s: String) -> String {
        s.lowercased()
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US"))
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: ".", with: "")
            .trimmingCharacters(in: .whitespaces)
    }

    /// An exact city or zone match for typed text.
    static func match(_ text: String) -> City? {
        let key = normalize(text)
        guard !key.isEmpty else { return nil }
        if let code = codes[key] { return City(name: code.0, timeZoneID: code.1) }
        return all.first { normalize($0.name) == key }
    }

    static func search(_ text: String, limit: Int = 8) -> [City] {
        let key = normalize(text)
        guard !key.isEmpty else { return [] }
        var results: [City] = []
        if let code = codes[key] { results.append(City(name: code.0, timeZoneID: code.1)) }
        let prefix = all.filter { normalize($0.name).hasPrefix(key) }
        let contains = all.filter { !normalize($0.name).hasPrefix(key) && normalize($0.name).contains(key) }
        for c in prefix + contains where !results.contains(c) {
            results.append(c)
            if results.count >= limit { break }
        }
        return results
    }

    /// A readable name for a zone: the first common city that uses it, else its own city part.
    static func displayName(for timeZoneID: String) -> String {
        if timeZoneID == "UTC" || timeZoneID == "GMT" { return "UTC" }
        if let c = common.first(where: { $0.1 == timeZoneID }) { return c.0 }
        let last = timeZoneID.split(separator: "/").last.map(String.init) ?? timeZoneID
        return last.replacingOccurrences(of: "_", with: " ")
    }
}
