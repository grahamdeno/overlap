import Foundation

enum DayKind: String, Hashable {
    case work, edge, night
}

/// Where someone is in their day, in words and a symbol, so color is never the only signal.
struct DayStage: Hashable {
    let kind: DayKind
    let word: String
    let symbol: String
    /// Short phrase for sentences: "before hours", "after hours", "at night".
    let phrase: String
}

enum TimeMath {
    static func calendar(_ tz: TimeZone) -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        return cal
    }

    /// Minutes after local midnight in `tz`.
    static func minutesOfDay(_ date: Date, in tz: TimeZone) -> Int {
        let c = calendar(tz).dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    /// How far `tz` is ahead of `base` at `date`, in minutes.
    static func offsetMinutes(of tz: TimeZone, from base: TimeZone, at date: Date) -> Int {
        (tz.secondsFromGMT(for: date) - base.secondsFromGMT(for: date)) / 60
    }

    static func offsetLabel(_ minutes: Int) -> String {
        if minutes == 0 { return "Same time" }
        let sign = minutes > 0 ? "+" : "−"
        let a = abs(minutes)
        let h = a / 60
        let m = a % 60
        return m == 0 ? "\(sign)\(h)h" : "\(sign)\(h):\(String(format: "%02d", m))"
    }

    /// Spoken form for VoiceOver and sentences: "6 hours ahead", "3 hours behind", "the same time".
    static func offsetWords(_ minutes: Int) -> String {
        if minutes == 0 { return "the same time" }
        let a = abs(minutes)
        let h = a / 60
        let m = a % 60
        var amount = h == 1 ? "1 hour" : "\(h) hours"
        if m > 0 { amount = h == 0 ? "\(m) minutes" : amount + " \(m) minutes" }
        return amount + (minutes > 0 ? " ahead" : " behind")
    }

    /// Calendar days between the local date in `tz` and in `base`: 1 means it's already tomorrow there.
    static func dayShift(_ date: Date, tz: TimeZone, base: TimeZone) -> Int {
        func dayIndex(_ zone: TimeZone) -> Int {
            let c = calendar(zone).dateComponents([.year, .month, .day], from: date)
            var utc = Calendar(identifier: .gregorian)
            utc.timeZone = TimeZone(identifier: "UTC")!
            let d = utc.date(from: DateComponents(year: c.year, month: c.month, day: c.day)) ?? date
            return Int((d.timeIntervalSince1970 / 86400).rounded())
        }
        return dayIndex(tz) - dayIndex(base)
    }

    static func stage(minutes m: Int, workStart: Int, workEnd: Int) -> DayStage {
        if workStart < workEnd, m >= workStart, m < workEnd {
            let word: String
            if m < workStart + 120 {
                word = "Start of day"
            } else if m >= workEnd - 90 {
                word = "Wrapping up"
            } else {
                word = "Mid-day"
            }
            return DayStage(kind: .work, word: word, symbol: "sun.max.fill", phrase: "in working hours")
        }
        if m >= 6 * 60, m < workStart {
            return DayStage(kind: .edge, word: "Before hours", symbol: "sunrise.fill", phrase: "before hours")
        }
        if m >= workEnd, m < 21 * 60 {
            return DayStage(kind: .edge, word: "Evening", symbol: "sunset.fill", phrase: "after hours")
        }
        return DayStage(kind: .night, word: "Night", symbol: "moon.fill", phrase: "at night")
    }

    static func stage(for p: Participant, at date: Date) -> DayStage {
        stage(minutes: minutesOfDay(date, in: p.timeZone), workStart: p.workStart, workEnd: p.workEnd)
    }

    /// A date on the same local day as `day` (in `tz`) at the given minutes.
    static func date(onDayOf day: Date, minutes: Int, in tz: TimeZone) -> Date {
        let cal = calendar(tz)
        let start = cal.startOfDay(for: day)
        return start.addingTimeInterval(TimeInterval(minutes * 60))
    }
}

/// Formats times in a chosen zone. 12-hour times read "7:00 am".
struct Clock {
    var use24: Bool

    private static var cache: [String: DateFormatter] = [:]

    private static func formatter(_ format: String, _ tz: TimeZone) -> DateFormatter {
        let key = format + "|" + tz.identifier
        if let f = cache[key] { return f }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = tz
        f.dateFormat = format
        f.amSymbol = "am"
        f.pmSymbol = "pm"
        cache[key] = f
        return f
    }

    func time(_ date: Date, in tz: TimeZone = .current) -> String {
        Self.formatter(use24 ? "HH:mm" : "h:mm a", tz).string(from: date)
    }

    /// "1500Z"
    func zulu(_ date: Date) -> String {
        Self.formatter("HHmm'Z'", TimeZone(identifier: "UTC")!).string(from: date)
    }

    func weekday(_ date: Date, in tz: TimeZone = .current) -> String {
        Self.formatter("EEE", tz).string(from: date)
    }

    func dayTitle(_ date: Date) -> String {
        Self.formatter("EEEE, MMM d", .current).string(from: date)
    }

    /// "THU 10", for day tags on the ruler.
    func dayTag(_ date: Date) -> String {
        Self.formatter("EEE d", .current).string(from: date).uppercased()
    }

    func shortDay(_ date: Date) -> String {
        Self.formatter("EEE, MMM d", .current).string(from: date)
    }

    /// Zone label for copied text: "EST" where a real abbreviation exists, else the city.
    func zoneLabel(_ tz: TimeZone, at date: Date) -> String {
        if let abbr = tz.abbreviation(for: date), !abbr.hasPrefix("GMT"), !abbr.hasPrefix("UTC"), abbr.count <= 5 {
            return abbr
        }
        if tz.identifier == "UTC" || tz.identifier == "GMT" { return "UTC" }
        return Cities.displayName(for: tz.identifier)
    }
}
