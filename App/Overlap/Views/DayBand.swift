import SwiftUI

/// Someone's 24 hours laid on your clock: a smooth sky gradient, a bar under their working hours,
/// and a line at the time being looked at.
struct DayBand: View {
    let participant: Participant
    /// Start of your day.
    let day: Date
    /// 0...1 across your day.
    let marker: Double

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
    let date: Date
    let day: Date
    let marker: Double
    let clock: Clock

    var body: some View {
        let stage = TimeMath.stage(for: participant, at: date)
        let offset = TimeMath.offsetMinutes(of: participant.timeZone, from: .current, at: date)
        let shift = TimeMath.dayShift(date, tz: participant.timeZone, base: .current)
        let time = clock.time(date, in: participant.timeZone)
        VStack(alignment: .leading, spacing: 10) {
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
            DayBand(participant: participant, day: day, marker: marker)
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

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
