import SwiftUI

/// Someone's 24 hours laid on your clock: a smooth sky gradient, a bar under their working hours,
/// and a line at the time being looked at.
struct DayBand: View {
    let participant: Participant
    /// Start of your day.
    let day: Date
    /// 0...1 across your day.
    let marker: Double
    /// Hours this person shares with you, drawn as amber windows.
    var shared: [TimeRange] = []

    var body: some View {
        let flags = workFlags
        VStack(spacing: 3) {
            LinearGradient(stops: stops, startPoint: .leading, endPoint: .trailing)
                .frame(height: 14)
                .clipShape(Capsule())
            HStack(spacing: 0) {
                ForEach(0..<48, id: \.self) { i in
                    Rectangle().fill(flags[i] ? Theme.ink : Color.clear)
                }
            }
            .frame(height: 4)
        }
        .overlay {
            GeometryReader { geo in
                ForEach(shared, id: \.self) { r in
                    let a = Shared.fraction(r.start, day: day, fromMinute: 0, toMinute: 1440)
                    let b = Shared.fraction(r.end, day: day, fromMinute: 0, toMinute: 1440)
                    RoundedRectangle(cornerRadius: 5)
                        .fill(Theme.sharedFill)
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(Theme.sharedEdge, lineWidth: 2))
                        .frame(width: max(4, geo.size.width * (b - a)), height: 20)
                        .offset(x: geo.size.width * a, y: -3)
                }
                let x = max(5, min(geo.size.width - 5, geo.size.width * marker))
                RoundedRectangle(cornerRadius: 1)
                    .fill(Theme.ink)
                    .frame(width: 2, height: geo.size.height + 6)
                    .offset(x: x - 1, y: -3)
                Circle()
                    .fill(Color.white)
                    .overlay(Circle().stroke(Theme.ink, lineWidth: 2))
                    .frame(width: 10, height: 10)
                    .offset(x: x - 5, y: 2)
            }
        }
        .accessibilityHidden(true)
    }

    private var stops: [Gradient.Stop] {
        (0...24).map { h in
            let date = day.addingTimeInterval(TimeInterval(h * 3600) + (h == 24 ? -60 : 0))
            let m = TimeMath.minutesOfDay(date, in: participant.timeZone)
            return Gradient.Stop(color: Theme.sky(minutes: m), location: Double(h) / 24)
        }
    }

    private var workFlags: [Bool] {
        (0..<48).map { i in
            let date = day.addingTimeInterval(TimeInterval(i * 1800 + 900))
            return TimeMath.stage(for: participant, at: date).kind == .work
        }
    }
}

struct DayBandAxis: View {
    let use24: Bool

    var body: some View {
        HStack {
            ForEach(Array(labels.enumerated()), id: \.offset) { pair in
                Text(pair.element)
                if pair.offset < labels.count - 1 { Spacer(minLength: 0) }
            }
        }
        .font(.caption2)
        .foregroundStyle(Theme.muted)
        .accessibilityHidden(true)
    }

    private var labels: [String] {
        use24 ? ["00", "06", "12", "18", "24"] : ["12a", "6a", "12p", "6p", "12a"]
    }
}

struct PersonRow: View {
    let participant: Participant
    let me: Participant
    let date: Date
    let day: Date
    let marker: Double
    let clock: Clock

    var body: some View {
        let stage = TimeMath.stage(for: participant, at: date)
        let offset = TimeMath.offsetMinutes(of: participant.timeZone, from: .current, at: date)
        let shift = TimeMath.dayShift(date, tz: participant.timeZone, base: .current)
        let time = clock.time(date, in: participant.timeZone)
        let shared: [TimeRange] = participant.isMe ? [] : Shared.ranges([participant, me], day: day)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 12) {
                StageBadge(stage: stage)
                VStack(alignment: .leading, spacing: 2) {
                    Text(participant.name)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                    Text("\(participant.city) · \(stage.word)")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(time)
                        .font(.title3.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.ink)
                    HStack(spacing: 4) {
                        if shift != 0 {
                            Text(clock.weekday(date, in: participant.timeZone))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.muted)
                        }
                        if !participant.isMe {
                            Text(TimeMath.offsetLabel(offset))
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Theme.chip, in: Capsule())
                                .foregroundStyle(Theme.ink)
                        }
                    }
                }
            }
            DayBand(participant: participant, day: day, marker: marker, shared: shared)
            SharedLine(isMe: participant.isMe, shared: shared, myStart: me.workStart, myEnd: me.workEnd, clock: clock, day: day)
        }
        .card()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText(stage: stage, offset: offset, shift: shift, time: time))
    }

    private func accessibilityText(stage: DayStage, offset: Int, shift: Int, time: String) -> String {
        var s = "\(participant.name), \(participant.city). \(time)"
        if shift > 0 { s += " tomorrow" } else if shift < 0 { s += " yesterday" }
        s += ". \(stage.word)."
        if !participant.isMe { s += " \(TimeMath.offsetWords(offset).capitalizedFirst) of you." }
        return s
    }
}

/// The words under a band, so shared hours never depend on color.
struct SharedLine: View {
    let isMe: Bool
    let shared: [TimeRange]
    let myStart: Int
    let myEnd: Int
    let clock: Clock
    let day: Date

    var body: some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 3)
                .fill(isMe ? Theme.ink : (shared.isEmpty ? Color.clear : Theme.sharedFill))
                .overlay(RoundedRectangle(cornerRadius: 3).stroke(isMe ? Theme.ink : (shared.isEmpty ? Theme.muted : Theme.sharedEdge), lineWidth: 1.5))
                .frame(width: 10, height: 10)
                .accessibilityHidden(true)
            Text(text)
                .font(.caption.weight(.semibold))
                .foregroundStyle(isMe ? Theme.muted : (shared.isEmpty ? Theme.muted : Theme.sharedInk))
        }
    }

    private var text: String {
        if isMe {
            let a = day.addingTimeInterval(TimeInterval(myStart * 60))
            let b = day.addingTimeInterval(TimeInterval(myEnd * 60))
            return "Your hours: \(clock.time(a)) to \(clock.time(b))"
        }
        if shared.isEmpty { return "No shared working hours" }
        return "Shared with you: \(Shared.text(shared, clock: clock)) · \(Shared.length(shared))"
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
