import SwiftUI

struct MeetingCard: View {
    let meeting: Meeting
    let insight: MeetingInsight
    let clock: Clock
    let isPast: Bool
    let onTry: () -> Void
    let onCopy: () -> Void
    let onPlace: (Attendee) -> Void

    @State private var copied = false

    /// " · in 2h 10m" before a meeting, " · now" during it.
    private var countdown: String {
        let now = Date()
        if meeting.start <= now, meeting.end > now { return " · now" }
        let secs = meeting.start.timeIntervalSince(now)
        guard secs > 0, secs < 24 * 3600 else { return "" }
        let mins = Int(secs / 60)
        return mins < 60 ? " · in \(mins)m" : " · in \(mins / 60)h \(mins % 60)m"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(clock.time(meeting.start))
                    .font(.title3.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                VStack(alignment: .leading, spacing: 2) {
                    Text(meeting.title)
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                    Text("\(clock.time(meeting.start)) to \(clock.time(meeting.end))\(countdown)")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 0)
            }

            if !insight.placed.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(insight.placed) { t in
                        AttendeeChip(time: t)
                    }
                }
            }

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: insight.isCalm ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .foregroundStyle(insight.isCalm ? Theme.calmMark : Theme.flagMark)
                    .accessibilityHidden(true)
                Text(insight.message)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(insight.isCalm ? Theme.calm : Theme.flag)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }

            if let better = insight.betterStart {
                Text("Fits everyone: \(clock.time(better))")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.accentDeep)
            } else if !insight.isCalm, !insight.placed.isEmpty {
                Text("No time today fits everyone's hours.")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            }

            ForEach(insight.unplaced.prefix(3)) { a in
                Button { onPlace(a) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "mappin.and.ellipse").accessibilityHidden(true)
                        Text("Place \(a.name)")
                            .lineLimit(1)
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.accent)
            }
            if insight.unplaced.count > 3 {
                Text("and \(insight.unplaced.count - 3) more not placed")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            }

            if !insight.placed.isEmpty {
                HStack(spacing: 10) {
                    Button {
                        onCopy()
                        copied = true
                    } label: {
                        Text(copied ? "Copied" : "Copy times").frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                    Button(action: onTry) {
                        Text("Try another time").frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                }
                .font(.subheadline.weight(.semibold))
            }
        }
        .card()
        .opacity(isPast ? 0.6 : 1)
    }
}

struct AttendeeChip: View {
    let time: AttendeeTime

    var body: some View {
        HStack(spacing: 6) {
            StageBadge(stage: time.stage, size: 24)
            Text(time.participant.firstName)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.ink)
            Text(time.time + (time.dayShift == 0 ? "" : " " + time.weekday))
                .font(.subheadline)
                .monospacedDigit()
                .foregroundStyle(Color(hex: 0x2A3240))
        }
        .padding(.leading, 4)
        .padding(.trailing, 10)
        .padding(.vertical, 4)
        .background(Theme.chip, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(time.participant.name), \(time.time), \(time.stage.word)")
    }
}
