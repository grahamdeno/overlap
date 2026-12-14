import SwiftUI
import WidgetKit

/// Overlap's widgets: the selected team's times next to yours, on the Home Screen and Lock Screen.
/// They read only the small copy the app writes to the shared App Group. Part of Overlap Pro.
@main
struct OverlapWidgetBundle: WidgetBundle {
    var body: some Widget {
        TeamTimesWidget()
    }
}

struct TeamTimesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TeamTimes", provider: TeamTimesProvider()) { entry in
            TeamTimesView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Team times")
        .description("Your team's local times next to yours.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

struct TeamTimesEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

struct TeamTimesProvider: TimelineProvider {
    func placeholder(in context: Context) -> TeamTimesEntry {
        TeamTimesEntry(date: .now, snapshot: Self.sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (TeamTimesEntry) -> Void) {
        completion(TeamTimesEntry(date: .now, snapshot: context.isPreview ? Self.sample : (WidgetSnapshot.load() ?? Self.sample)))
    }

    /// One entry a minute for the next hour, so the times stay current.
    func getTimeline(in context: Context, completion: @escaping (Timeline<TeamTimesEntry>) -> Void) {
        let snapshot = WidgetSnapshot.load()
        let start = Calendar.current.dateInterval(of: .minute, for: .now)?.start ?? .now
        let entries = (0..<60).map { TeamTimesEntry(date: start.addingTimeInterval(Double($0) * 60), snapshot: snapshot) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    /// Made-up people for the widget gallery.
    static let sample = WidgetSnapshot(
        teamName: "Platform",
        zones: [
            .init(timeZoneID: "America/Los_Angeles", workStart: 540, workEnd: 1020, names: ["Mei T."]),
            .init(timeZoneID: "America/Denver", workStart: 540, workEnd: 1020, names: ["Dev P."]),
            .init(timeZoneID: "America/Chicago", workStart: 540, workEnd: 1020, names: ["Ana R.", "Joe D."]),
        ],
        myStart: 540, myEnd: 1020, use24: false, isPro: true)
}

/// One zone's line: name, time and status, computed for the entry's minute.
struct WidgetZoneLine {
    let zone: String
    let short: String
    let time: String
    let mark: ClockMark
    let names: String

    init(_ z: WidgetSnapshot.Zone, at date: Date, use24: Bool) {
        let tz = TimeZone(identifier: z.timeZoneID) ?? .current
        zone = TeamClock.zoneName(tz, at: date)
        short = tz.abbreviation(for: date) ?? zone
        time = Clock(use24: use24).time(date, in: tz)
        mark = TeamClock.mark(minutes: TimeMath.minutesOfDay(date, in: tz), workStart: z.workStart, workEnd: z.workEnd)
        names = TeamClock.namesSummary(z.names, shown: 1)
    }
}

struct TeamTimesView: View {
    @Environment(\.widgetFamily) private var family
    let entry: TeamTimesEntry

    var body: some View {
        if let s = entry.snapshot, s.isPro {
            if s.zones.isEmpty {
                message("Open Overlap and add people to \(s.teamName.isEmpty ? "a team" : s.teamName).")
            } else {
                content(s)
            }
        } else if entry.snapshot == nil {
            message("Open Overlap to set up your team.")
        } else {
            message("Widgets are part of Overlap Pro.")
        }
    }

    @ViewBuilder
    private func content(_ s: WidgetSnapshot) -> some View {
        let lines = s.zones.map { WidgetZoneLine($0, at: entry.date, use24: s.use24) }
        let mine = TeamClock.mark(minutes: TimeMath.minutesOfDay(entry.date, in: .current), workStart: s.myStart, workEnd: s.myEnd)
        let myTime = Clock(use24: s.use24).time(entry.date)
        switch family {
        case .accessoryInline:
            Text(lines.prefix(2).map { "\($0.short) \($0.time)" }.joined(separator: " · "))
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                ForEach(Array(lines.prefix(3).enumerated()), id: \.offset) { _, l in
                    HStack(spacing: 4) {
                        Image(systemName: l.mark.symbol).font(.caption2)
                        Text(l.zone).lineLimit(1)
                        Spacer(minLength: 2)
                        Text(l.time).monospacedDigit()
                    }
                    .font(.caption)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(l.zone), \(l.time), \(l.mark.status.spoken)")
                }
            }
        default:
            let shown = family == .systemSmall ? 3 : 4
            VStack(alignment: .leading, spacing: family == .systemSmall ? 4 : 5) {
                Text(s.teamName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                ForEach(Array(lines.prefix(shown).enumerated()), id: \.offset) { _, l in
                    row(name: family == .systemSmall ? l.zone : "\(l.zone) · \(l.names)", time: l.time, mark: l.mark)
                }
                Spacer(minLength: 0)
                Divider()
                row(name: "You", time: myTime, mark: mine).fontWeight(.semibold)
            }
        }
    }

    private func row(name: String, time: String, mark: ClockMark) -> some View {
        HStack(spacing: 5) {
            Image(systemName: mark.symbol)
                .font(.caption2)
                .foregroundStyle(mark.isOff ? Color.purple : Color.orange)
                .frame(width: 14)
            Text(name).font(.caption).lineLimit(1)
            Spacer(minLength: 4)
            if family != .systemSmall {
                // The word as well as the symbol, where there's room.
                Text(mark.status.word).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            Text(time).font(.caption.weight(.semibold)).monospacedDigit().lineLimit(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(time), \(mark.status.spoken)")
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.leading)
    }
}
